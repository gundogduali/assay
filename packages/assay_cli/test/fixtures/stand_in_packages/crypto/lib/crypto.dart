/// A stand-in for the crypto library: declarations only.
library;

import 'dart:convert';

abstract class Hash extends Converter<List<int>, Digest> {
  const Hash();

  int get blockSize;

  @override
  external Digest convert(List<int> input);

  @override
  ByteConversionSink startChunkedConversion(Sink<Digest> sink);
}

const Hash md5 = _Hash('md5', 64);

const Hash sha1 = _Hash('sha1', 64);

const Hash sha224 = _Hash('sha224', 64);

const Hash sha256 = _Hash('sha256', 64);

const Hash sha384 = _Hash('sha384', 128);

const Hash sha512 = _Hash('sha512', 128);

/// One hash function, which [name] tells apart from the others.
final class _Hash extends Hash {
  const _Hash(this.name, this.blockSize);

  final String name;

  @override
  final int blockSize;

  @override
  external ByteConversionSink startChunkedConversion(Sink<Digest> sink);
}

class Hmac extends Converter<List<int>, Digest> {
  external Hmac(Hash hash, List<int> key);

  @override
  external Digest convert(List<int> input);

  @override
  external ByteConversionSink startChunkedConversion(Sink<Digest> sink);
}

class Digest {
  Digest(this.bytes);

  final List<int> bytes;

  @override
  external bool operator ==(Object other);

  @override
  external int get hashCode;

  @override
  external String toString();
}
