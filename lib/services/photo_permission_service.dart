import '../models/models.dart';

enum PhotoPermissionState {
  notRequested,
  granted,
  denied;

  String get label => switch (this) {
        PhotoPermissionState.notRequested => 'Not requested yet',
        PhotoPermissionState.granted => 'Granted',
        PhotoPermissionState.denied => 'Denied (text-only allowed)',
      };
}

class AttachmentValidationResult {
  final bool isValid;
  final String? error;

  const AttachmentValidationResult.valid()
      : isValid = true,
        error = null;

  const AttachmentValidationResult.invalid(this.error) : isValid = false;
}

/// Manages on-demand photo permission requests and attachment validation.
/// Permission is NEVER requested at app launch — only when the staff member
/// explicitly taps "Attach Photo".
class PhotoPermissionService {
  static const int maxAttachmentBytes = 5 * 1024 * 1024; // 5 MB
  static const List<String> allowedMimeTypes = [
    'image/jpeg',
    'image/png',
    'image/webp',
  ];

  /// When true, simulates the user denying the OS photo permission dialog.
  bool simulateDenied;
  PhotoPermissionState state;

  PhotoPermissionService({
    this.simulateDenied = false,
    this.state = PhotoPermissionState.notRequested,
  });

  /// Requests permission only when attaching a photo.
  Future<PhotoPermissionState> requestPermissionIfNeeded() async {
    if (simulateDenied) {
      state = PhotoPermissionState.denied;
      return state;
    }
    if (state == PhotoPermissionState.granted) {
      return state;
    }
    state = PhotoPermissionState.granted;
    return state;
  }

  void resetPermission() {
    state = PhotoPermissionState.notRequested;
  }

  static AttachmentValidationResult validateAttachment(IssueAttachment attachment) {
    final mime = attachment.mimeType.toLowerCase();
    if (!allowedMimeTypes.contains(mime)) {
      return AttachmentValidationResult.invalid(
        'Unsupported file type ($mime). Please attach JPEG, PNG, or WebP.',
      );
    }
    if (attachment.sizeBytes <= 0 || attachment.sizeBytes > maxAttachmentBytes) {
      return AttachmentValidationResult.invalid(
        'File size (${attachment.readableSize}) exceeds the 5 MB limit.',
      );
    }
    return const AttachmentValidationResult.valid();
  }

  static String? validateNotes(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Please describe the issue before submitting.';
    if (trimmed.length < 5) return 'Notes must be at least 5 characters.';
    if (trimmed.length > 500) return 'Notes must be 500 characters or fewer.';
    return null;
  }

  /// Available image attachments for issue reporting.
  static const List<IssueAttachment> availablePhotos = [
    IssueAttachment(
      fileName: 'shower_drain_leak.jpg',
      mimeType: 'image/jpeg',
      sizeBytes: 420 * 1024,
      synthetic: true,
    ),
    IssueAttachment(
      fileName: 'linen_stain_detail.png',
      mimeType: 'image/png',
      sizeBytes: 1280 * 1024,
      synthetic: true,
    ),
  ];
}
