---
name: worktree-workflow
description: >
  Manage task worktree changes, coherent commits, formatting,
  branch history, and integration. Load before committing
  or integrating changes in a Git worktree-based development
  workflow.
---

# Worktree Workflow

## Source of Truth

Treat the task's worktree branch as the source of its
changes and the unit of integration.

Preserve existing work and branch history.

Do not transfer changes by copying files into the
integration branch as a substitute for Git integration.

## Before Changes

Inspect the relevant repository and working tree state
when operations could interfere with existing work.

Identify the current branch, task ownership, and
intended integration target when relevant.

Respect repository-specific rules and existing changes.

Do not assume that unrelated changes belong to this task.

## Commits

Commit meaningful, coherent changes on the task branch
as work progresses.

Prefer commits that can be understood and reverted
independently where practical.

Include only changes belonging to the task.

Do not stage unrelated modifications.

## Formatting

Format owned changes before committing using the
repository's applicable formatter.

Include intended formatting in the same coherent commit.

Account for formatters that touch child modules,
generated files, or run asynchronously.

Inspect the resulting diff before staging and committing.

Do not leave formatting changes to appear unexpectedly
after a commit.

## Verification

Run checks appropriate to the change and repository.

Verify relevant behavior and inspect failures.

Do not represent incomplete or unverified work
as completed and verified.

## Integration

Integrate completed work through Git branch history
when integration is within the authorized scope.

Normally merge the task branch into the intended
integration branch using:

    git merge --no-ff <task-branch>

Preserve the task boundary and individual commits.

Follow repository-specific history rules or explicit
user instructions when they specify another approach.

Snapshots and patches may support testing or review,
but do not replace normal branch integration.

Inspect the integration result and perform relevant
post-integration verification.

## Mixed or Unfinished Changes

Preserve unrelated, mixed, or unfinished changes.

Organize intended changes into appropriate commits
without abandoning existing branch history.

Report unresolved conflicts, incomplete work,
or integration blockers.

## Boundaries

Respect existing ownership, verification, push,
deployment, destructive-operation, and cleanup boundaries.

Do not force-push, discard existing work, delete branches
or worktrees, publish, or deploy without authorization.

Do not introduce unnecessary approval questions
for routine authorized work.
