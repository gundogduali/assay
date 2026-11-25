import 'dart:async';

Future<int> load() async => 1;

Future<int> run() async {
  try {
    return load();
  } on Exception {
    return 0;
  }
}

Future<int> get loaded async {
  try {
    return load();
  } on Exception {
    return 0;
  }
}

class Store {
  Future<int> count() async {
    try {
      return load();
    } on Exception {
      return 0;
    }
  }

  static Future<int> shared() async {
    try {
      return load();
    } on Exception {
      return 0;
    }
  }
}

Future<int> nested(FutureOr<int> Function() later) async {
  final count = () async {
    try {
      return load();
    } on Exception {
      return 0;
    }
  };
  Future<int> local() async {
    try {
      return later();
    } on Exception {
      return 0;
    }
  }

  try {
    try {
      return await count() + await local();
    } on StateError {
      return load();
    }
  } on Exception {
    return 0;
  }
}

Future<Object> wider(Future<int>? cached) async {
  try {
    return cached ?? load();
  } on Exception {
    return 0;
  }
}

dynamic untyped() async {
  try {
    return load();
  } on Exception {
    return 0;
  }
}
