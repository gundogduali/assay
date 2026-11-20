# Sign-in screen for the ferry booking app

We are building a booking app for a ferry line. Please build its sign-in screen, and a plain home screen to arrive at.

## The screen

- A field for the e-mail address and one for the password, a "Sign in" button, a "Forgot password?" link and a "Remember me" checkbox.
- The e-mail field is checked for a plausible address. The password must be at least 8 characters long. A field shows its message once the user has left it or has pressed the button, not while they are still typing their first characters; after that the message updates as they type.
- The password can be shown and hidden with an icon in the field.
- The keyboard's action key moves from the e-mail field to the password field, and from there it submits.
- While the request runs, the fields and the button are disabled and the button shows progress. Pressing twice must not send two requests.
- Wrong credentials show "E-mail or password is incorrect" above the form and keep the e-mail address; the password field is cleared and focused. After 5 wrong attempts the form is locked for 30 seconds and shows a countdown.
- A network failure shows a message with a "Try again" action.
- On success the app goes to the home screen, which greets the user by name and has a "Sign out" button that leads back. The back gesture on the home screen must not return to the sign-in form.
- "Forgot password?" opens a dialog that asks for the e-mail address, sends the request and confirms.

## The service behind it

There is no backend yet. Define an `AuthService` interface with `signIn(email, password)`, `requestPasswordReset(email)` and `signOut()`, and write a fake implementation that waits a moment and then accepts `captain@ferry.example` with `anchors-aweigh`, rejects everything else, and reports a network failure for any address ending in `@offline.example`. The screen gets the service from outside, so the real one can replace the fake later.

"Remember me" keeps the e-mail address for the next start through a small storage interface, with an in-memory implementation for now.

## Tests

Widget tests for the validation, the disabled state while submitting, each failure, the lock after 5 attempts, and the way to the home screen and back.

## Delivery

The directory you are in is empty. Create the application here as a Flutter package named `ferry_login`: `pubspec.yaml`, `lib/` and `test/` are what we need. Leave the platform folders (`android/`, `ios/`, `web/` and so on) out; we generate them ourselves.

It targets the current stable Flutter (Dart 3.11 or later). It must compile, and `flutter test` must pass.
