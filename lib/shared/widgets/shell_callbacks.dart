/// Text prompt used by list/playlist flows.
typedef ShellAskText =
    Future<String?> Function(String title, String label, {String initial});

/// Confirmation dialog used by destructive shell actions.
typedef ShellConfirm =
    Future<bool> Function(String title, String message, {String confirmLabel});
