# Agent models

Which model and effort each kind of work runs on. The orchestrator names both for every delegate it starts; a delegate that is given none inherits the orchestrator's model, the most expensive one, and Wave 1 ran its mechanical Ports on it until the driver asked why.

| Work | Model | Effort |
| --- | --- | --- |
| Orchestrating a Wave: order, merges | the thread's model (Fable 5.2 or Opus 5.5) | medium |
| A Port, small or one that opens a Wave or touches hardware | Opus 5.5 | medium |
| Exploration, reading documentation, searching the tree | Sonnet 5.5 | medium |
| Code review of the Wave's branch, diagnosing a hard bug | Fable 5.2 | high |
| Final audit of a ticket, after its `/code-review` | ChatGPT Astra 6.2 | high |

- **Account**: the driver says which account the delegates run on, and it changes with the usage limits. When the driver has not said it for this session, ask before starting the first delegate.
- **Astra**: runs on another provider, so it is started with `delegate_task`, never as a native subagent. It reads the ticket and the branch's diff, and reports; the fixes stay with whoever owns the ticket.
- **Fast mode**: off, unless the driver asks for it.
- **Commits**: the `Co-Authored-By` line of a commit names the model that did the work, the delegate's own and not the orchestrator's.
