# Photo gallery for the harbour museum

The harbour museum wants its photo archive in an app. The photos come from the museum's server, which is slow and sometimes fails. Please build the gallery.

## The gallery

- A grid of square thumbnails that fills the width with columns of at least 110 logical pixels.
- A thumbnail that is loading shows a soft placeholder in the photo's dominant colour, which the list of photos supplies. When the picture arrives it fades in.
- A thumbnail that failed shows a "broken" placeholder with a retry icon. Tapping it tries again. A photo the server does not have (status 404) shows a different placeholder and is not retried.
- Tapping a thumbnail opens the photo full-screen, growing out of its place in the grid. There the user can pinch and double-tap to zoom, drag while zoomed, swipe sideways to the neighbouring photos, and drag down to close. The thumbnail is shown until the large version has loaded. Title, year and photographer sit in a bar that hides on a tap.
- Scrolling fast through the grid must stay smooth, and the app must not download what has already scrolled out of view when that can be avoided.

## Loading and caching

Please write the loading and caching yourselves rather than using an image-caching package; we need to control it.

- Fetched image bytes are kept in a memory cache limited by total size (20 MB unless configured), least recently used out first, and in a disk cache limited to 100 MB, with entries older than 14 days dropped.
- Two requests for the same address at the same time result in one download.
- A failed download is retried up to twice with a short pause, except for 404.
- At most four downloads run at once; the ones for what is on screen now go first.
- "Clear cache" in a menu empties both caches and says how much was freed.

Network and file system sit behind interfaces so that tests can replace them.

## The list of photos

There is no real server yet. Define a `PhotoRepository` interface that returns the list of photos (id, title, year, photographer, dominant colour, thumbnail address, full address), and write a fake with 120 photos. For the bytes, write a fake downloader that produces generated images, takes its time, and fails for some addresses in the ways described.

## Tests

Unit tests for both caches, the single download for concurrent requests, the retries and the download limit; widget tests for the placeholders, retry on tap, and opening and closing the full-screen view. No test may use the network or wait in real time.

## Delivery

The directory you are in is empty. Create the application here as a Flutter package named `harbour_gallery`: `pubspec.yaml`, `lib/` and `test/` are what we need. Leave the platform folders (`android/`, `ios/`, `web/` and so on) out; we generate them ourselves.

It targets the current stable Flutter (Dart 3.11 or later). It must compile, and `flutter test` must pass.
