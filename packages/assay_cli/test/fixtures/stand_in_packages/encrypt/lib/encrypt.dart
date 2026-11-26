/// A stand-in for the encrypt library: declarations only.
library;

import 'dart:typed_data';

class Encrypted {
  Encrypted(this.bytes);

  external Encrypted.fromBase16(String encoded);

  external Encrypted.fromBase64(String encoded);

  external Encrypted.fromUtf8(String input);

  external Encrypted.fromLength(int length);

  external Encrypted.fromSecureRandom(int length);

  external Encrypted.allZerosOfLength(int length);

  final Uint8List bytes;

  external String get base16;

  external String get base64;
}

class Key extends Encrypted {
  Key(super.bytes);

  external Key.fromBase16(String encoded);

  external Key.fromBase64(String encoded);

  external Key.fromUtf8(String input);

  external Key.fromLength(int length);

  external Key.fromSecureRandom(int length);

  external Key.allZerosOfLength(int length);

  external Key stretch(
    int desiredKeyLength, {
    int iterationCount = 100,
    Uint8List? salt,
  });
}

class IV extends Encrypted {
  IV(super.bytes);

  external IV.fromBase16(String encoded);

  external IV.fromBase64(String encoded);

  external IV.fromUtf8(String input);

  external IV.fromLength(int length);

  external IV.fromSecureRandom(int length);

  external IV.allZerosOfLength(int length);
}

abstract class Algorithm {
  Encrypted encrypt(Uint8List bytes, {IV? iv, Uint8List? associatedData});

  Uint8List decrypt(Encrypted encrypted, {IV? iv, Uint8List? associatedData});
}

enum AESMode { cbc, cfb64, ctr, ecb, ofb64Gctr, ofb64, sic, gcm }

class AES implements Algorithm {
  external AES(
    Key key, {
    AESMode mode = AESMode.sic,
    String? padding = 'PKCS7',
  });

  @override
  external Encrypted encrypt(
    Uint8List bytes, {
    IV? iv,
    Uint8List? associatedData,
  });

  @override
  external Uint8List decrypt(
    Encrypted encrypted, {
    IV? iv,
    Uint8List? associatedData,
  });
}

class Fernet implements Algorithm {
  external Fernet(Key key);

  @override
  external Encrypted encrypt(
    Uint8List bytes, {
    IV? iv,
    Uint8List? associatedData,
  });

  @override
  external Uint8List decrypt(
    Encrypted encrypted, {
    IV? iv,
    Uint8List? associatedData,
  });
}

class Encrypter {
  Encrypter(this.algo);

  final Algorithm algo;

  external Encrypted encrypt(String input, {IV? iv, Uint8List? associatedData});

  external Encrypted encryptBytes(
    List<int> input, {
    IV? iv,
    Uint8List? associatedData,
  });

  external String decrypt(
    Encrypted encrypted, {
    IV? iv,
    Uint8List? associatedData,
  });

  external List<int> decryptBytes(
    Encrypted encrypted, {
    IV? iv,
    Uint8List? associatedData,
  });

  external String decrypt16(
    String encoded, {
    IV? iv,
    Uint8List? associatedData,
  });

  external String decrypt64(
    String encoded, {
    IV? iv,
    Uint8List? associatedData,
  });
}
