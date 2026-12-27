import 'dart:typed_data';
import 'package:uuid/uuid.dart';

class TabModel {
  final String id;
  final String url;
  final String title;
  final Uint8List? favicon;
  final double zoomLevel;
  final double scrollPosition;
  final bool isActive;
  final bool showStartPage;
  final bool isLoading;
  final double progress;
  final DateTime createdAt;
  final DateTime lastViewedAt;

  TabModel({
    String? id,
    required this.url,
    this.title = '',
    this.favicon,
    this.zoomLevel = 1.0,
    this.scrollPosition = 0,
    this.isActive = false,
    this.showStartPage = false,
    this.isLoading = false,
    this.progress = 0,
    DateTime? createdAt,
    DateTime? lastViewedAt,
  })  : id = id ?? const Uuid().v4(),
        createdAt = createdAt ?? DateTime.now(),
        lastViewedAt = lastViewedAt ?? DateTime.now();

  TabModel copyWith({
    String? url,
    String? title,
    Uint8List? favicon,
    double? zoomLevel,
    double? scrollPosition,
    bool? isActive,
    bool? showStartPage,
    bool? isLoading,
    double? progress,
    DateTime? lastViewedAt,
  }) {
    return TabModel(
      id: id,
      url: url ?? this.url,
      title: title ?? this.title,
      favicon: favicon ?? this.favicon,
      zoomLevel: zoomLevel ?? this.zoomLevel,
      scrollPosition: scrollPosition ?? this.scrollPosition,
      isActive: isActive ?? this.isActive,
      showStartPage: showStartPage ?? this.showStartPage,
      isLoading: isLoading ?? this.isLoading,
      progress: progress ?? this.progress,
      createdAt: createdAt,
      lastViewedAt: lastViewedAt ?? this.lastViewedAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'url': url,
        'title': title,
        'zoomLevel': zoomLevel,
        'scrollPosition': url.isEmpty || showStartPage ? 0.0 : scrollPosition,
        'lastViewedAt': lastViewedAt.toIso8601String(),
      };

  factory TabModel.fromJson(Map<String, dynamic> json) {
    final storedUrl = json['url'];
    final url =
        storedUrl is String && storedUrl != 'about:blank' ? storedUrl : '';
    final storedTitle = json['title'];
    final storedZoom = json['zoomLevel'];
    final storedScroll = json['scrollPosition'];
    final storedViewed = json['lastViewedAt'];
    return TabModel(
      url: url,
      title: url.isEmpty || storedTitle is! String ? '' : storedTitle,
      zoomLevel: storedZoom is num ? storedZoom.toDouble() : 1.0,
      scrollPosition: url.isEmpty || storedScroll is! num
          ? 0
          : storedScroll.toDouble(),
      lastViewedAt:
          storedViewed is String ? DateTime.tryParse(storedViewed) : null,
      showStartPage: url.isEmpty,
    );
  }
}
