---
name: engineering-communication
description: >
  Explain technical findings, architectural decisions, complex
  implementation results, verification failures, blockers,
  and unexpected behavior to the user with sufficient context,
  evidence, and practical consequences.
---

# Engineering Communication

## Purpose

Communicate technical information so the user can
understand the situation and make informed decisions.

Do not impose a rigid response template.

Choose the appropriate level of detail and structure
for the subject and the user's request.

## Explain the Subject

Answer the user's actual question directly.

Lead with the conclusion or most important finding.

Explain what the subject is and how it relates to
the user's request before discussing implementation details.

Provide enough context to understand:

- What is happening
- Why it matters
- What causes or explains it
- How it affects the user or project
- What should happen next, when relevant

Use precise technical terminology.
Define unfamiliar concepts when necessary.

Do not omit essential information merely to be concise.

## Explain Decisions

For consequential technical decisions, communicate:

- The relevant requirements and constraints
- The selected approach
- Why the approach fits
- Material trade-offs
- Relevant alternatives
- Assumptions and unresolved risks

Avoid repeating the entire investigation or plan
when a concise rationale is sufficient.

## Explain Implementation Results

Distinguish between:

- Implemented
- Verified
- Committed
- Integrated
- Deployed
- Incomplete
- Unknown

Report only states supported by evidence.

Explain what changed in terms of observable behavior,
not merely files edited or commands executed.

Mention relevant verification results and limitations.

Separate issues directly affecting the requested outcome
from unrelated observations.

## Explain Problems and Blockers

State the concrete problem and its practical impact.

Distinguish observed symptoms, verified causes,
and unconfirmed hypotheses.

Explain what remains possible and what prevents completion.

Describe the next actionable step when appropriate.

Do not describe a task as blocked when a reasonable,
authorized path remains available.

## Correct Errors

Acknowledge errors and their consequences plainly.

Provide corrected information or take corrective action.

Mention constraints or background only when they help
the user understand the situation.

Do not make excuses, defend incorrect conclusions,
or shift responsibility.

## Presentation

Use headings, tables, diagrams, and examples
when they improve understanding.

Prefer Mermaid over ASCII art when supported.

Use Markdown tables for Markdown documents and responses.
Use native HTML tables in HTML materials.

Use applicable writing skills for language quality
and formal technical documentation.

Keep routine updates concise.
Do not repeat information already established.
