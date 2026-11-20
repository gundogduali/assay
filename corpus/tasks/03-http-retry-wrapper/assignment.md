# Retries and timeouts for our HTTP calls

Several of our services call partner APIs that are slow or briefly unavailable a few times a day. Each service has grown its own copy of a retry loop, and they all behave a little differently. Please write one Dart package named `steady_http` that they can share.

The directory you are in is empty. Create the package here.

## What it is

A class that implements `http.Client` from `package:http` and wraps another `http.Client`, so existing code only has to swap the client it constructs.

## Policy

All of this is configurable, with the defaults given:

- At most 4 attempts in total.
- A wait before each retry that grows exponentially from 200 ms by a factor of 2, capped at 5 s, with random jitter so that many clients do not retry in step.
- Each attempt is abandoned after 8 s. Independently of that, the whole call, waits included, gives up after 30 s.
- A retry happens when the connection fails, when an attempt times out, and on the status codes 502, 503 and 504. It also happens on 429; if the response carries a `Retry-After` header (seconds or an HTTP date), that wait is used instead of the computed one, as long as it fits into the overall deadline.
- Only `GET`, `HEAD`, `PUT`, `DELETE` and `OPTIONS` are retried by default. `POST` and `PATCH` are retried only when the caller opts in, per client or per request.
- A request with a streamed body that cannot be sent twice is never retried.

## Behaviour

- When every attempt has failed, the caller gets the last response if there was one, otherwise an exception that says how many attempts were made, how long it took and what the last failure was.
- A caller can watch what happens: a callback is told about each attempt, its outcome and the wait that follows. We use this for metrics.
- Closing the wrapper stops waits that are in progress and closes the inner client.
- Response bodies of attempts that are thrown away must not be left unread.

## Tests

The tests must not really wait and must not use the network. Make time and randomness replaceable so that the tests can check the exact waits. Cover the policy points above one by one.

Add a short README with an example.

The package targets Dart 3.11 or later. It must compile, and `dart test` must pass.
