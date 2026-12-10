# Foundations {#foundations}

A hook changes, participates in, or observes a particular dispatch path. Identify the dispatch point before assigning a technique name. An import slot belongs to a caller image. An implementation entry belongs to a function body. A managed method can have several execution paths under one name.

## Name the boundary and the owner

Start with the intended call and identify who chooses its destination. The processor reads instructions at a native entry. The loader populates a pointer used by a caller image. The Objective-C runtime resolves a selector against a class. ART can interpret a method or execute compiled code. A supported event interface defines which event it exposes and where in the operation it delivers it.

A native entry detour is a mechanism. Microsoft Detours is an implementation. An import-slot change is a separate mechanism. Loading a library into a process is a deployment step. Inspection of entry bytes is a detection method. Frameworks can combine these in one product, so counting framework names gives no consistent measure of coverage.

| Surface | Object to inspect | Natural scope |
| --- | --- | --- |
| Native entry | Loaded code and its image identity | Calls reaching that entry |
| Loader binding | Import records and the resolved slot | Call sites consuming that slot |
| Object dispatch | Class or interface identity and the selected implementation | Lookups through that dispatch route |
| Managed code | Method identity, code version and execution mode | Runtime-defined or transformed path |
| Supported callbacks | Policy/registration identity and event description | Operations reported by the contract |

## Separate interception from adjacent work

Injection, launch wrapping and embedded agents change how code becomes available. Static binary or bytecode rewriting changes an artifact before it executes. Event tracing emits observations, which may have no ability to influence the event. Class loading changes how a definition is found, while a proxy adds a dispatch object in a call path. Record these independently even when a tool uses several together. [Deployment models and framework names](deployment-boundaries.md)

## Compare a saved destination with a new dispatch

Calling a saved destination can preserve original behavior. Looking up the same name again may re-enter the wrapper. The consequences depend on where the address was saved, when it can become invalid, and whether an older runtime version remains active. “Original” should identify a specific build, method version, or baseline phase.

The four case studies follow the same sequence of origin, fixture, mechanism, detection, and limitations. Use the [coverage matrix](coverage.md) to locate areas that still need evidence.
