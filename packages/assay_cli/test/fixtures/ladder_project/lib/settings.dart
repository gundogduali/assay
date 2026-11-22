var retries = 3;

Duration timeoutFor(int attempt) => Duration(seconds: attempt * 30);
