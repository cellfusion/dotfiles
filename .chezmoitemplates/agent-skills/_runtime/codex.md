> **Runtime tool mapping**
>
> | Logical name | Implementation in this environment |
> |---|---|
> | `[ask-user]` | Present choices and wait for the user's response; never decide silently |
> | `[dispatch-subagent: X]` | Read `agent-communication`; use only the native delegation mechanism available and authorized in the current runtime |
> | `[resume-subagent]` | Use the same child's supported follow-up API or the verified terminal route already selected; unknown delivery never warrants automatic replacement |
> | `[deterministic-loop]` | Unavailable; run the loop yourself and count iterations |
> | `[todo]` | Task list tool; use an external ledger file when unavailable |
> | `[web-search]` | `web_search` |
> | `[retry-outside-sandbox]` | Request escalation only through a supported approval flow when allowed. Otherwise report the blocked operation; do not retry outside the sandbox |
>
> Identify the agent runtime and terminal host independently. In Rex, use `rex` for explicitly
> requested terminal launches and pane handoffs, not `hc`. The presence of an executable does
> not identify the host. Follow the actual tool contract; do not recreate prepared sessions.
