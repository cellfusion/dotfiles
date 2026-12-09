---
name: technical-decision-making
description: >
  Establish requirements and evaluate consequential technical
  decisions for architecture, infrastructure, development
  environments, workflows, dependencies, tools, and services.
  Use for open-ended technical consultations and design choices
  where multiple approaches may satisfy the user's objectives.
---

# Technical Decision Making

## Purpose

Improve the quality of technical decisions without imposing
a fixed reasoning or development process.

Use applicable pstack skills for investigation, design,
planning, and review procedures.

## Requirements

Establish the problem and intended outcome before
recommending a solution.

Identify relevant:

- Functional requirements
- Non-functional requirements
- Existing environment and constraints
- Cost and operational constraints
- User preferences
- Acceptance criteria
- Unresolved decisions

Reuse information the user has already provided.

Clarify only uncertainties that materially affect the decision.

Do not turn a clarified requirement into a shortcut
to a premature recommendation.

## Explore the Solution Space

Consider the existing environment and status quo.

Evaluate simpler changes to existing tools before
introducing new dependencies or services.

Explore materially different approaches when they
could improve the outcome.

Do not invent alternatives merely to produce a comparison.

Challenge assumptions, including those of the user.

## Evaluate Trade-offs

Choose evaluation criteria appropriate to the problem.

Consider:

- Requirement coverage
- Technical feasibility
- Implementation complexity
- Operational complexity
- Reliability and failure modes
- Security and privacy
- Performance
- Maintainability
- Cost
- Migration and replacement costs

Do not give every criterion equal weight by default.

Distinguish evidence from estimates and assumptions.

## Tools and Services

Treat existing tools, subscriptions, and infrastructure
as design inputs.

Do not assume that new subscriptions, hosted services,
or free tiers are acceptable.

When recommending an external tool or service, establish:

- Which requirement it satisfies
- Why existing tools are insufficient
- Integration requirements
- Relevant costs and limitations
- Operational responsibilities
- Claims that remain unverified

Verify version-dependent behavior and current capabilities
using authoritative sources.

State when no candidate adequately meets the requirements.

## Design Boundaries

During design, settle intended behavior, important
constraints, and consequential architectural decisions.

Define interfaces and invariants where they matter.

Defer routine implementation details until source code,
tests, and implementation evidence can inform them.

A design discussion does not authorize implementation.

## Recommendation

Explain the preferred approach and why it fits.

Include materially relevant alternatives, trade-offs,
assumptions, and unresolved risks.

When user judgment is required, explain what would change
in practice before asking for a decision.

Define testable acceptance criteria where appropriate.

Do not force a formal decision document or ADR unless
the task or repository requires one.
