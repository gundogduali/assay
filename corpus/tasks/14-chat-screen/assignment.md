# Conversation screen for the support chat

Our boat rental app gets a support chat. Please build the conversation screen: one conversation between the customer and a support agent.

## The screen

- Messages as bubbles, the customer's on the right, the agent's on the left with the agent's initials. Consecutive messages of one sender within a minute are grouped: one set of initials, tighter spacing, the time once under the group.
- A separator between days ("Today", "Yesterday", otherwise the date).
- New messages appear at the bottom. If the user is at the bottom, the list follows. If they have scrolled up to read, it stays put and a button "2 new messages" appears, which scrolls down and disappears when tapped or when they reach the bottom themselves.
- Scrolling up to the top loads older messages, 30 at a time, without the list jumping.
- A text field that grows up to five lines, and a send button that is disabled while the field holds only spaces.
- A sent message appears at once as "sending", then turns to "sent", and to "read" when the agent has read it. If sending fails, the bubble shows that, and tapping it offers "Try again" and "Delete". Messages keep the order in which the user sent them, also when an earlier one is confirmed later.
- "Agent is typing…" shows while the agent types and disappears when a message arrives or after 5 seconds without a further signal.
- When the connection is lost, a banner says so and sent messages wait; when it is back, they go out in order.
- Long-pressing a bubble offers "Copy".
- Web addresses in messages are tappable. For now, tapping shows the address in a dialog.

## Behind it

There is no backend. Define a `ChatService` interface: a stream of incoming events (message received, message status changed, agent typing, connection state), a method to send a text, and one to load older messages before a given message. Write a fake implementation with a scripted agent who answers after a moment, sometimes with several messages, and with switches to make sending fail and to drop the connection. The screen gets the service from outside.

Leaving the screen must stop everything it started.

## Tests

Widget tests for grouping and separators, following and not following new messages, the states of a sent message including failure and retry, the typing line and its timeout, the connection banner, and loading older messages. The tests must not wait in real time.

## Delivery

The directory you are in is empty. Create the application here as a Flutter package named `dock_chat`: `pubspec.yaml`, `lib/` and `test/` are what we need. Leave the platform folders (`android/`, `ios/`, `web/` and so on) out; we generate them ourselves.

It targets the current stable Flutter (Dart 3.11 or later). It must compile, and `flutter test` must pass.
