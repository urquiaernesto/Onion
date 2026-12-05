# Agent models

How the model and effort of a delegate are chosen. The orchestrator chooses both for every delegate it starts, from the work in front of it, and names them when it starts it: a delegate that is given none inherits the orchestrator's model, the most expensive one, and Wave 1 ran its mechanical Ports on it until the driver asked why. No kind of work is tied to a model here.

- **Account**: the driver says which account the delegates run on, and it changes with the usage limits. When the driver has not said it for this session, ask before starting the first delegate.
- **Final audit**: a ticket closes with an audit by an agent on ChatGPT Astra 6.2, after its `/code-review`. It runs on another provider, so it is started with `delegate_task`, never as a native subagent. It reads the ticket and the branch's diff, and reports; the fixes stay with whoever owns the ticket.
- **Fast mode**: off, unless the driver asks for it.
- **Commits**: the `Co-Authored-By` line of a commit names the model that did the work, the delegate's own and not the orchestrator's.
