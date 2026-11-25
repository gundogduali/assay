final Set<String>? everyone = {'all'};

class Tags {
  Tags(this.names, this._own);

  static final Set<String>? shared = {'shared'};

  final Set<String>? names;

  final Set<String>? _own;

  Set<String> all(Set<String>? more, Map<String, int>? counts) {
    final local = more;
    return {
      if (more != null) ...more,
      if (null != more) ...more,
      if ((more) != null) ...more,
      if (local != null) ...local,
      if (names != null) ...names!,
      if (_own != null) ..._own!,
      if (shared != null) ...shared!,
      if (everyone != null) ...everyone!,
      ...{if (counts != null) ...counts}.keys,
      if (more != null) ...more!,
      if (more != null) ...(more),
      if (this.names != null) ...this.names!,
      if (_own != null) ..._own,
    };
  }
}
