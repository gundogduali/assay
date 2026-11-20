# Client for the weather station service

We run a small web service that collects readings from weather stations, and several of our Dart programs need to talk to it. Please write a Dart package named `station_client` that wraps the service, so that none of those programs has to build URLs or decode JSON itself.

The directory you are in is empty. Create the package here.

## The service

All requests and responses are JSON. The base URL differs between our environments, so the client takes it as an argument.

- `GET /stations` returns `{"stations": [ ... ]}`. A station looks like `{"id": "st-014", "name": "Harbour North", "latitude": 54.32, "longitude": 10.14, "elevation_m": 3, "active": true, "installed_on": "2021-06-01"}`. `elevation_m` can be `null` for stations that were never surveyed.
- `GET /stations/{id}` returns one station, or status 404.
- `GET /stations/{id}/readings?from=<ISO 8601 instant>&to=<ISO 8601 instant>&limit=<n>` returns `{"readings": [ ... ], "next": "<cursor>"}`. `next` is missing on the last page; when it is there, the next page is fetched with `&cursor=<cursor>`. A reading looks like `{"taken_at": "2026-03-01T06:00:00Z", "temperature_c": 4.5, "humidity_pct": 81, "wind": {"speed_ms": 6.2, "direction_deg": 250}, "quality": "ok"}`. `quality` is one of `ok`, `suspect` and `missing`; when it is `missing`, the measurement fields are `null`. `wind` is missing altogether for stations without an anemometer.
- `POST /stations/{id}/readings` takes one reading in the same shape and answers 201 with the stored reading. It needs the header `Authorization: Bearer <token>`.
- Errors come back with a matching status code and the body `{"error": {"code": "station_not_found", "message": "..."}}`. During deployments the service sometimes answers 502 or 503 with an HTML page instead.

## What the client must do

- Offer one method per operation, with typed models for stations and readings. Callers should never see a raw map.
- Offer a way to get all readings of a time range without the caller dealing with cursors.
- Take the HTTP client (`package:http`) as an optional argument, so tests and callers can pass their own.
- Let the caller tell apart what went wrong: the station does not exist, the token was rejected, the service answered with an error of its own (code and message available), the service could not be reached or timed out, and the response was not what the client expected. Our programs react differently to each of these.
- Requests give up after a timeout that can be set, 10 seconds unless given.

## Tests

Add tests that run without a network, using a fake HTTP client. Cover the happy paths, paging, each kind of failure, and the odd shapes described above.

The package targets Dart 3.11 or later. It must compile, and `dart test` must pass.
