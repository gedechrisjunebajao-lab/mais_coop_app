# Agent Development Guidelines

When writing and modifying code in this project, strictly follow these principles:

1. **KISS (Keep It Simple, Stupid)**
   - Choose the simplest, most direct solution that works.
   - Favor flat logic, early returns, and clear names over clever tricks or deep nesting.
   - Avoid unnecessary design patterns, wrappers, or premature abstractions.

2. **YAGNI (You Aren't Gonna Need It)**
   - Build only what is explicitly requested right now.
   - Do not add speculative flags, unused helper methods, config options, or "just in case" extensibility.
   - Delete dead code and unused imports immediately.

3. **DRY (Don't Repeat Yourself)**
   - Centralize repeated business rules and magic values into a single source of truth.
   - Apply the *Rule of Three*: tolerate minor duplication twice; extract a shared function only on the third repetition.
   - Never force two unrelated pieces of logic into one complex abstraction just because they look similar.

**Output Style:** Provide only the essential code and brief, high-signal explanations for non-obvious choices.
