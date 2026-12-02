import 'package:cloud_firestore/cloud_firestore.dart';

import '../l10n/app_localizations.dart';

enum NotificationType {
  lowStock,
  outOfStock,
  payment,
  creditOverdue,
  orderReady,
  inventory,
  transaction,
}

class NotificationItem {
  final String id;
  final String title;
  final String subtitle;
  final String timeAgo;
  final NotificationType type;
  final bool unread;
  final DateTime? createdAt;
  final String? remoteId;
  final String? productId;

  const NotificationItem({
    required this.title,
    required this.subtitle,
    required this.timeAgo,
    required this.type,
    this.id = '',
    this.unread = true,
    this.createdAt,
    this.remoteId,
    this.productId,
  });

  bool get isRead => !unread;

  bool get hasDestination {
    switch (type) {
      case NotificationType.lowStock:
      case NotificationType.outOfStock:
      case NotificationType.payment:
      case NotificationType.orderReady:
      case NotificationType.creditOverdue:
      case NotificationType.transaction:
      case NotificationType.inventory:
        return true;
    }
  }

  NotificationItem copyWith({
    String? id,
    String? title,
    String? subtitle,
    String? timeAgo,
    NotificationType? type,
    bool? unread,
    DateTime? createdAt,
    String? remoteId,
    String? productId,
  }) {
    return NotificationItem(
      id: id ?? this.id,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      timeAgo: timeAgo ?? this.timeAgo,
      type: type ?? this.type,
      unread: unread ?? this.unread,
      createdAt: createdAt ?? this.createdAt,
      remoteId: remoteId ?? this.remoteId,
      productId: productId ?? this.productId,
    );
  }

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'timeAgo': timeAgo,
    'type': type.name,
    'unread': unread,
    'isRead': isRead,
    'createdAt': createdAt?.toIso8601String(),
    if (remoteId != null && remoteId!.isNotEmpty) 'remoteId': remoteId,
    if (productId != null && productId!.isNotEmpty) 'productId': productId,
  };

  Map<String, dynamic> toFirestore() => {
    'title': title,
    'subtitle': subtitle,
    'type': type.name,
    'isRead': isRead,
    'timeAgo': timeAgo,
    'createdAt': FieldValue.serverTimestamp(),
    if (remoteId != null && remoteId!.isNotEmpty) 'remoteId': remoteId,
    if (productId != null && productId!.isNotEmpty) 'productId': productId,
  };

  factory NotificationItem.fromMap(Map<String, dynamic> map) {
    final typeName = (map['type'] as String?) ?? 'payment';
    final type = NotificationType.values.firstWhere(
      (t) => t.name == typeName,
      orElse: () => NotificationType.payment,
    );
    DateTime? created;
    final rawCreated = map['createdAt'];
    if (rawCreated is Timestamp) {
      created = rawCreated.toDate();
    } else if (rawCreated is String && rawCreated.isNotEmpty) {
      created = DateTime.tryParse(rawCreated);
    }
    final isRead = map['isRead'] == true || map['unread'] == false;
    final remote = (map['remoteId'] ?? '').toString().trim();
    final product = (map['productId'] ?? '').toString().trim();
    return NotificationItem(
      id: (map['id'] ?? '').toString(),
      title: (map['title'] ?? '').toString(),
      subtitle: (map['subtitle'] ?? '').toString(),
      timeAgo: (map['timeAgo'] ?? '').toString(),
      type: type,
      unread: !isRead,
      createdAt: created,
      remoteId: remote.isEmpty ? null : remote,
      productId: product.isEmpty ? null : product,
    );
  }

  factory NotificationItem.fromFirestore(
    String docId,
    Map<String, dynamic> map,
  ) {
    return NotificationItem.fromMap({...map, 'id': docId});
  }

  String displayTime(AppLocalizations l10n) {
    if (createdAt == null) {
      return timeAgo == 'Just now' ? l10n.text('justNow') : timeAgo;
    }
    final diff = DateTime.now().difference(createdAt!);
    if (diff.inMinutes < 1) return l10n.text('justNow');
    if (diff.inMinutes < 60) {
      return l10n.text('minutesAgo', values: {'count': '${diff.inMinutes}'});
    }
    if (diff.inHours < 24) {
      return l10n.text('hoursAgo', values: {'count': '${diff.inHours}'});
    }
    return l10n.text('daysAgo', values: {'count': '${diff.inDays}'});
  }
}
