# An event bus for the app's modules

The modules of our application should not know each other, but they need to tell each other what happened: an order was placed, the user signed out, the connection came back. Please write a Dart package named `signal_bus` with an event bus built on Dart streams.

The directory you are in is empty. Create the package here.

## What we need

- Events are plain Dart objects of any class. `bus.publish(event)` sends one.
- `bus.on<T>()` gives a stream of the events of type `T`, subclasses included. `bus.on<Object>()` therefore gives every event.
- Each listener gets events in the order they were published.
- By default events are delivered asynchronously. A bus can be created for synchronous delivery, which we want in tests.
- Sticky events: `bus.publish(event, sticky: true)` keeps the latest event of that exact type, and a listener that subscribes later gets it first. `bus.latest<T>()` reads it and `bus.removeSticky<T>()` forgets it.
- `bus.once<T>()` completes with the next event of type `T`, with an optional timeout.
- Request and reply: `bus.request<Reply>(event, timeout: ...)` publishes an event and completes with the first reply some handler gives through `bus.respond<Request, Reply>(handler)`. It fails when nobody replies in time.
- A listener that throws must not stop the others from getting the event, and must not break the bus. Such failures go to an error handler given when the bus is created, together with the event and the stack trace.
- `bus.close()` ends all streams. Publishing on a closed bus is a programming mistake and should be reported as one. Closing twice is harmless.
- We need to see what is going on while debugging: an optional observer is told about every published event and how many listeners it reached.

Listeners come and go all the time, also while an event is being delivered. A cancelled subscription must leave nothing behind in the bus.

## Tests

Please test each point, in both delivery modes where that makes a difference.

Add a short README with an example of two modules talking through the bus.

The package targets Dart 3.11 or later and needs no dependency apart from what the tests use. It must compile, and `dart test` must pass.
