import 'package:flutter/material.dart';

import '../../models/models.dart';
import '../../services/photo_permission_service.dart';
import '../../state/app_controller.dart';
import '../theme.dart';
import '../widgets/status_badges.dart';

class IssueReportScreen extends StatefulWidget {
  final AppController controller;
  final RoomAssignment room;

  const IssueReportScreen({
    super.key,
    required this.controller,
    required this.room,
  });

  @override
  State<IssueReportScreen> createState() => _IssueReportScreenState();
}

class _IssueReportScreenState extends State<IssueReportScreen> {
  final _formKey = GlobalKey<FormState>();
  final _notesCtrl = TextEditingController();
  String _category = kIssueCategories.first;
  IssueAttachment? _selectedAttachment;
  String? _attachmentError;
  String? _permissionNotice;
  bool _submitting = false;
  SyncState _formState = SyncState.saved;
  QueueItem? _submittedItem;

  @override
  void dispose() {
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _onAttachPhotoPressed() async {
    setState(() {
      _attachmentError = null;
      _permissionNotice = null;
    });

    // Request permission ONLY when user explicitly asks to attach a photo.
    final permission = await widget.controller.photoService.requestPermissionIfNeeded();
    if (!mounted) return;

    if (permission == PhotoPermissionState.denied) {
      setState(() {
        _selectedAttachment = null;
        _permissionNotice =
            'Photo permission denied. You can still submit a text-only issue report without a photo.';
      });
      return;
    }

    final picked = await showModalBottomSheet<IssueAttachment>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Attach Photo',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            for (final photo in PhotoPermissionService.availablePhotos)
              ListTile(
                leading: const Icon(Icons.image_outlined, color: AppTheme.primary),
                title: Text(photo.fileName, style: const TextStyle(fontSize: 13.5)),
                subtitle: Text('${photo.mimeType} · ${photo.readableSize}',
                    style: const TextStyle(fontSize: 12)),
                onTap: () => Navigator.pop(ctx, photo),
              ),
          ],
        ),
      ),
    );

    if (picked == null) return;
    final validation = PhotoPermissionService.validateAttachment(picked);
    if (!validation.isValid) {
      setState(() {
        _selectedAttachment = null;
        _attachmentError = validation.error;
      });
      return;
    }

    setState(() {
      _selectedAttachment = picked;
      _attachmentError = null;
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_attachmentError != null) return;

    setState(() {
      _submitting = true;
      _formState = SyncState.pendingSync;
    });

    final result = await widget.controller.queueIssueReport(
      room: widget.room,
      category: _category,
      notes: _notesCtrl.text,
      attachment: _selectedAttachment,
    );

    if (!mounted) return;
    setState(() {
      _submitting = false;
      _submittedItem = result;
      _formState = result.syncState;
    });
  }

  @override
  Widget build(BuildContext context) {
    final photoService = widget.controller.photoService;

    return Scaffold(
      appBar: AppBar(title: Text('Report Issue · Room ${widget.room.roomId}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_submittedItem != null) ...[
            Card(
              color: _submittedItem!.syncState == SyncState.confirmed
                  ? const Color(0xFFF0FDF4)
                  : const Color(0xFFFFFBEB),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: _submittedItem!.syncState == SyncState.confirmed
                      ? const Color(0xFF86EFAC)
                      : const Color(0xFFFCD34D),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _submittedItem!.syncState == SyncState.confirmed
                                ? 'Issue Confirmed'
                                : 'Issue Saved Locally (Pending Sync)',
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                          ),
                        ),
                        SyncStateBadge(state: _submittedItem!.syncState),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _submittedItem!.syncState == SyncState.confirmed
                          ? 'Reference: ${_submittedItem!.issueRef}'
                          : 'No reference yet. Assigned automatically once synced.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: _submittedItem!.syncState == SyncState.confirmed
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Back to Room'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ] else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Issue Details',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                            ),
                          ),
                          SyncStateBadge(state: _formState),
                        ],
                      ),
                      const SizedBox(height: 14),
                      DropdownButtonFormField<String>(
                        initialValue: _category,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                          prefixIcon: Icon(Icons.category_outlined),
                        ),
                        items: kIssueCategories
                            .map((cat) => DropdownMenuItem(value: cat, child: Text(cat)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => _category = v);
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _notesCtrl,
                        minLines: 3,
                        maxLines: 5,
                        maxLength: 500,
                        decoration: const InputDecoration(
                          labelText: 'Notes',
                          hintText: 'Describe the issue clearly (at least 5 characters)…',
                          alignLabelWithHint: true,
                        ),
                        validator: PhotoPermissionService.validateNotes,
                      ),
                      const SizedBox(height: 12),

                      // Optional photo attachment
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.photo_camera_outlined,
                                    size: 18, color: AppTheme.mutedInk),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Photo Attachment (Optional) · ${photoService.state.label}',
                                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              onPressed: _onAttachPhotoPressed,
                              icon: const Icon(Icons.attach_file),
                              label: Text(
                                _selectedAttachment == null ? 'Attach Photo' : 'Change Photo',
                              ),
                            ),
                            if (_permissionNotice != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  _permissionNotice!,
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                                ),
                              ),
                            ],
                            if (_attachmentError != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEE2E2),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  _attachmentError!,
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF991B1B)),
                                ),
                              ),
                            ],
                            if (_selectedAttachment != null) ...[
                              const SizedBox(height: 8),
                              ListTile(
                                dense: true,
                                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                                tileColor: Colors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                  side: const BorderSide(color: AppTheme.cardBorder),
                                ),
                                leading: const Icon(Icons.image, color: AppTheme.primary),
                                title: Text(_selectedAttachment!.fileName,
                                    style: const TextStyle(fontSize: 12.5)),
                                subtitle: Text(
                                  '${_selectedAttachment!.mimeType} · ${_selectedAttachment!.readableSize}',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                trailing: IconButton(
                                  tooltip: 'Remove photo',
                                  icon: const Icon(Icons.close, size: 18),
                                  onPressed: () => setState(() => _selectedAttachment = null),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      FilledButton.icon(
                        onPressed: _submitting ? null : _submit,
                        icon: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.send_rounded),
                        label: Text(
                          _selectedAttachment == null
                              ? 'Submit Issue'
                              : 'Submit Issue with Photo',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
