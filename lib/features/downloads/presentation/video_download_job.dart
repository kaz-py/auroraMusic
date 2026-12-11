/// One video download shown by the video downloads page.
class VideoDownloadJob {
  VideoDownloadJob(this.id, this.url);
  final String id;
  final Uri url;
  double progress = 0;
  String? path;
  String? error;
  bool active = true;
}
