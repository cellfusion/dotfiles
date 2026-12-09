import assert from 'node:assert/strict';
import {execFileSync, spawn} from 'node:child_process';
import {chmodSync, existsSync, mkdirSync, mkdtempSync, readFileSync, realpathSync, rmSync, symlinkSync, writeFileSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join, resolve} from 'node:path';
import {createInterface} from 'node:readline';
import {test} from 'node:test';
import {fileURLToPath} from 'node:url';

const adapter = fileURLToPath(new URL('../private_dot_local/bin/executable_codex-task-master', import.meta.url));
const issue = 'https://github.com/example/project/issues/42';

const fakeNpx = `#!/usr/bin/env node
const fs = require('node:fs');
const readline = require('node:readline');
const send = (id, result) => console.log(JSON.stringify({jsonrpc:'2.0', id, result}));
readline.createInterface({input:process.stdin}).on('line', line => {
  const {id, method, params} = JSON.parse(line);
  if (method === 'initialize') {
    send(id, {protocolVersion:'2025-03-26',capabilities:{tools:{}},serverInfo:{name:'fixture',version:'1'}});
    return;
  }
  if (method !== 'tools/call') return;
  const {name, arguments: args} = params;
  fs.appendFileSync(process.env.HOME + '/upstream.log', JSON.stringify({name, args, storage:process.env.TASKMASTER_STORAGE_TYPE, upstreamHome:process.env.HOME, modelKey:Boolean(process.env.OPENAI_API_KEY), prd:name === 'parse_prd' ? fs.readFileSync(args.input,'utf8') : undefined, prdMode:name === 'parse_prd' ? fs.statSync(args.input).mode & 0o777 : undefined}) + '\\n');
  const path = args.projectRoot + '/.taskmaster/tasks/tasks.json';
  const data = JSON.parse(fs.readFileSync(path));
  const tasks = data.master.tasks;
  const [parentId, subtaskId] = (args.id || '').split('.');
  const parent = tasks.find(task => String(task.id) === parentId);
  const current = subtaskId ? parent?.subtasks?.find(task => String(task.id) === subtaskId) : parent;
  let value;
  switch (name) {
    case 'get_tasks':
      value = {tasks};
      break;
    case 'get_task':
      value = current;
      break;
    case 'add_task':
      value = {taskId: tasks.length + 1};
      tasks.push({id:value.taskId, title:args.title, description:args.description, status:'pending'});
      break;
    case 'add_subtask':
      parent.subtasks ||= [];
      value = {id:parent.subtasks.length + 1,title:args.title,status:'pending'};
      parent.subtasks.push(value);
      break;
    case 'set_task_status':
      current.status = args.status;
      value = current;
      break;
    case 'update_task':
    case 'update_subtask':
      current.metadata = {...current.metadata, ...JSON.parse(args.metadata)};
      value = current;
      break;
    default:
      value = {name};
  }
  fs.writeFileSync(path, JSON.stringify(data));
  send(id,{content:[{type:'text',text:JSON.stringify({data:value})}]});
});
`;

function setup(t, {lingerAfterInput = false} = {}) {
  const path = realpathSync(mkdtempSync(join(tmpdir(), 'codex-task-master-')));
  t.after(() => rmSync(path, {recursive: true, force: true}));
  const home = join(path, 'home');
  const bin = join(path, 'bin');
  const repo = join(path, 'repo');
  const linked = join(path, 'linked');
  for (const dir of [home, bin, repo]) mkdirSync(dir);
  const mock = join(bin, 'npx');
  const linger = "process.stdin.once('end', () => setTimeout(() => {}, 8000));\n";
  writeFileSync(mock, lingerAfterInput ? fakeNpx + linger : fakeNpx);
  chmodSync(mock, 0o700);
  const git = (...args) => execFileSync('/usr/bin/git', ['-C', repo, ...args], {stdio: 'ignore'});
  git('init', '-q');
  git('remote', 'add', 'origin', 'git@github.com:example/project.git');
  git('-c', 'user.name=Test', '-c', 'user.email=test@example.invalid', '-c', 'commit.gpgSign=false', 'commit', '--allow-empty', '-qm', 'initial');
  git('worktree', 'add', '--detach', linked, 'HEAD');
  const env = {...process.env, HOME: home, PATH: `${bin}:${process.env.PATH}`, OPENAI_API_KEY: 'fixture'};
  return {path, home, repo, linked, env,
    log: () => readFileSync(join(home, '.local/share/task-master/runtime/upstream.log'), 'utf8').trim().split('\n').map(JSON.parse)};
}

function connect(t, env, cwd, mode) {
  const proc = spawn(process.execPath, [adapter, mode], {cwd, env, stdio: ['pipe', 'pipe', 'pipe']});
  let stderr = '';
  proc.stderr.on('data', data => { stderr += data; });
  const pending = new Map();
  let id = 0;
  const reader = createInterface({input: proc.stdout});
  reader.on('line', line => {
    const response = JSON.parse(line);
    pending.get(response.id)?.resolve(response);
    pending.delete(response.id);
  });
  proc.once('exit', code => {
    for (const {reject} of pending.values()) reject(new Error(`adapter exited ${code}: ${stderr}`));
  });
  t.after(() => proc.kill());
  return {
    request(method, params) {
      id += 1;
      return new Promise((resolve, reject) => {
        pending.set(id, {resolve, reject});
        proc.stdin.write(JSON.stringify({jsonrpc: '2.0', id, method, params}) + '\n');
      });
    },
    async call(name, args) {
      return (await this.request('tools/call', {name, arguments: args})).result;
    },
  };
}

test('returns tool results when the upstream stays alive after stdin closes', {timeout: 5000}, async t => {
  const fixture = setup(t, {lingerAfterInput: true});
  const session = connect(t, fixture.env, fixture.repo, 'development');
  const result = await session.call('get_tasks', {});
  assert.equal(result.isError, undefined, JSON.stringify(result));
  assert.deepEqual(JSON.parse(result.content[0].text).data.tasks, []);
});

test('development restricts tools, deduplicates issues across worktrees, and rejects stale metadata', {timeout: 25000}, async t => {
  const fixture = setup(t);
  const first = connect(t, fixture.env, fixture.repo, 'development');
  const second = connect(t, fixture.env, fixture.linked, 'development');
  const listing = (await first.request('tools/list')).result.tools;
  assert.ok(listing.some(tool => tool.name === 'add_task'));
  assert.ok(!listing.some(tool => tool.name === 'parse_prd'));
  const args = {title: 'Issue task', description: 'Fix it', issue};
  const results = await Promise.all([first.call('add_task', args), second.call('add_task', args)]);
  assert.ok(results.every(result => !result.isError), JSON.stringify(results));
  assert.equal(fixture.log().filter(row => row.name === 'add_task').length, 1);
  assert.ok(fixture.log().every(row => row.storage === 'file'));
  assert.ok(fixture.log().every(row => row.upstreamHome === join(fixture.home, '.local/share/task-master/runtime') && !row.modelKey));
  assert.ok(fixture.log().every(row => row.args.projectRoot.startsWith(join(fixture.home, '.local/share/task-master/projects') + '/')));
  assert.equal((await first.call('add_task', {...args, projectRoot: fixture.path})).isError, true);
  assert.equal((await first.call('add_task', {...args, prompt: 'Use AI'})).isError, true);
  assert.equal((await first.call('add_task', {...args, issue: 'https://github.com/other/repo/issues/42'})).isError, true);
  assert.equal((await first.call('add_task', {...args, issue: issue + '\n'})).isError, true);
  const status = {id:'1', status:'in-progress', expected_status:'pending'};
  assert.equal((await first.call('set_task_status', status)).isError, undefined);
  assert.equal((await second.call('set_task_status', status)).isError, undefined);
  assert.equal((await second.call('set_task_status', {...status, status:'done'})).isError, true);
  assert.equal(fixture.log().filter(row => row.name === 'set_task_status').length, 1);
  assert.equal((await first.call('update_task_metadata', {id:'1', expected_revision:0, worktree:fixture.path})).isError, true);
  const progress = await first.call('update_task_metadata', {id: '1', expected_revision: 0, progress: 'working', worktree: fixture.linked});
  assert.equal(progress.isError, undefined);
  const stale = await second.call('update_task_metadata', {id: '1', expected_revision: 0, progress: 'stale'});
  assert.equal(stale.isError, true);
  const writes = fixture.log().filter(row => row.name === 'update_task');
  assert.equal(writes.length, 1);
  const metadata = JSON.parse(writes[0].args.metadata);
  assert.match(metadata.updated_at, /^\d{4}-\d{2}-\d{2}T/);
  assert.equal(metadata.worktree, fixture.linked);
  assert.equal((await first.call('add_subtask', {id:'1', title:'Child', description:'Child work'})).isError, undefined);
  assert.equal((await first.call('set_task_status', {id:'1.1', status:'done', expected_status:'pending'})).isError, undefined);
  assert.equal((await second.call('update_task_metadata', {id:'1.1', expected_revision:0, progress:'Final child evidence'})).isError, undefined);
  assert.equal(fixture.log().filter(row => row.name === 'update_subtask').length, 1);
  assert.equal((await first.call('set_task_status', {id:'1', status:'done', expected_status:'in-progress'})).isError, undefined);
  assert.equal((await first.call('update_task_metadata', {id:'1', expected_revision:1, progress:'after completion'})).isError, true);
  assert.equal(fixture.log().filter(row => row.name === 'update_task').length, 1);

  const generated = {title: 'Design task', description: 'Generated from PRD'};
  assert.equal((await first.call('add_task', generated)).isError, undefined);
  assert.equal((await second.call('add_task', generated)).isError, undefined);
  const designIssue = issue.replace(/42$/, '43');
  assert.equal((await first.call('update_task_metadata', {
    id: '2', expected_revision: 0, issue: designIssue,
  })).isError, undefined);
  assert.equal((await second.call('add_task', {...generated, issue: designIssue})).isError, undefined);
  assert.equal(fixture.log().filter(row => row.name === 'add_task').length, 2);
});

test('design admits workspace PRDs, appends tasks, and refuses writes outside the tools', {timeout: 15000}, async t => {
  const fixture = setup(t);
  const design = connect(t, fixture.env, fixture.repo, 'design');
  const listing = (await design.request('tools/list')).result.tools;
  assert.ok(listing.some(tool => tool.name === 'parse_prd'));
  const prd = join(fixture.repo, 'approved.md');
  writeFileSync(prd, 'A PRD');
  const outside = join(fixture.path, 'outside.md');
  writeFileSync(outside, 'Outside');
  symlinkSync(outside, join(fixture.repo, 'symlink.md'));
  assert.equal((await design.call('parse_prd', {input: outside})).isError, true);
  assert.equal((await design.call('parse_prd', {input: 'symlink.md'})).isError, true);
  assert.equal((await design.call('parse_prd', {input: 'approved.md', force: true})).isError, true);
  writeFileSync(join(fixture.repo, 'huge.md'), Buffer.alloc(256 * 1024 + 1));
  assert.equal((await design.call('parse_prd', {input:'huge.md'})).isError, true);
  const result = await design.call('parse_prd', {input: 'approved.md'});
  assert.equal(result.isError, undefined, JSON.stringify(result));
  const [parse] = fixture.log();
  assert.equal(parse.name, 'parse_prd');
  assert.equal(parse.modelKey, true);
  assert.notEqual(parse.args.input, resolve(prd));
  assert.ok(parse.args.input.startsWith(parse.args.projectRoot + '/.prd-'));
  assert.equal(parse.prd, 'A PRD');
  assert.equal(parse.prdMode, 0o600);
  assert.equal(existsSync(parse.args.input), false);
  assert.equal(readFileSync(prd, 'utf8'), 'A PRD');
  assert.equal(parse.args.append, true);
  assert.equal(parse.args.force, false);
  assert.equal((await design.call('expand_task', {id: '1', force: true})).isError, true);
});
