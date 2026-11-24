/// The digest SHA-256, for the names the agent plugin gives files. The
/// plugin is built with nothing but the Dart SDK, which has no digest of
/// its own, so it computes this one itself.
library;

// The numbers in this file are those of the standard of SHA-256: the
// rotations and shifts, the offsets into the message schedule and the
// places of the eight working variables, which a reader compares with it.
// ignore_for_file: no_magic_number

import 'dart:typed_data';

/// The SHA-256 digest of [bytes], as 64 lower-case hexadecimal digits.
String sha256Hex(List<int> bytes) {
  final hash = Uint32List.fromList(_initial);
  final message = _padded(bytes);
  final words = Uint32List(_rounds);
  for (var block = 0; block < message.length; block += _blockBytes) {
    _compress(hash, words, ByteData.sublistView(message, block));
  }
  return [
    for (final word in hash) word.toRadixString(16).padLeft(_wordDigits, '0'),
  ].join();
}

/// [bytes] with the padding of SHA-256: a one bit, zeros, and the length of
/// the message in bits, up to a whole number of blocks.
Uint8List _padded(List<int> bytes) {
  final length = bytes.length + 1 + _lengthBytes;
  final blocks = (length + _blockBytes - 1) ~/ _blockBytes;
  final padded = Uint8List(blocks * _blockBytes)
    ..setAll(0, bytes)
    ..[bytes.length] = _oneBit;
  ByteData.sublistView(
    padded,
  ).setUint64(padded.length - _lengthBytes, bytes.length * _bitsPerByte);
  return padded;
}

/// Mixes the block at the start of [block] into [hash], with [words] as
/// the room for its message schedule.
void _compress(Uint32List hash, Uint32List words, ByteData block) {
  for (var index = 0; index < _blockWords; index++) {
    words[index] = block.getUint32(index * _wordBytes);
  }
  for (var index = _blockWords; index < _rounds; index++) {
    final w15 = words[index - 15];
    final w2 = words[index - 2];
    final s0 = _rotate(w15, 7) ^ _rotate(w15, 18) ^ (w15 >> 3);
    final s1 = _rotate(w2, 17) ^ _rotate(w2, 19) ^ (w2 >> 10);
    words[index] = words[index - 16] + s0 + words[index - 7] + s1;
  }
  final v = Uint32List.fromList(hash);
  for (var index = 0; index < _rounds; index++) {
    final s1 = _rotate(v[4], 6) ^ _rotate(v[4], 11) ^ _rotate(v[4], 25);
    final choice = (v[4] & v[5]) ^ (~v[4] & v[6]);
    final t1 = v[7] + s1 + choice + _roundConstants[index] + words[index];
    final s0 = _rotate(v[0], 2) ^ _rotate(v[0], 13) ^ _rotate(v[0], 22);
    final majority = (v[0] & v[1]) ^ (v[0] & v[2]) ^ (v[1] & v[2]);
    v
      ..setRange(1, _hashWords, v)
      ..[4] += t1
      ..[0] = t1 + s0 + majority;
  }
  for (var index = 0; index < _hashWords; index++) {
    hash[index] += v[index];
  }
}

/// [word] rotated right by [bits].
int _rotate(int word, int bits) =>
    ((word >> bits) | (word << (_wordBits - bits))) & _wordMask;

const _wordBits = 32;
const _wordMask = 0xFFFFFFFF;
const _wordBytes = 4;
const _wordDigits = 8;
const _bitsPerByte = 8;
const _blockBytes = 64;
const _blockWords = 16;
const _lengthBytes = 8;
const _hashWords = 8;
const _rounds = 64;
const _oneBit = 0x80;

const _initial = [
  0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, //
  0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
];

const _roundConstants = [
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, //
  0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc,
  0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7,
  0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3,
  0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5,
  0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];
