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

  static IconData _categoryIcon(String category) => switch (category) {
        'Plumbing' => Icons.water_drop_outlined,
        'Electrical' => Icons.bolt_rounded,
        'Linens' => Icons.bed_outlined,
        'Appliance' => Icons.kitchen_outlined,
        'Cleanliness' => Icons.cleaning_services_outlined,
        'Safety' => Icons.health_and_safety_outlined,
        _ => Icons.more_horiz_rounded,
      };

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
      backgroundColor: Colors.white,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Attach Photo',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.ink),
            ),
            const SizedBox(height: 12),
            for (final photo in PhotoPermissionService.availablePhotos)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: const BorderSide(color: AppTheme.cardBorder),
                  ),
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceTint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.image_outlined, color: AppTheme.primary),
                  ),
                  title: Text(photo.fileName,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                  subtitle: Text('${photo.mimeType} · ${photo.readableSize}',
                      style: const TextStyle(fontSize: 12, color: AppTheme.mutedInk)),
                  onTap: () => Navigator.pop(ctx, photo),
                ),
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
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          if (_submittedItem != null)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                  color: _submittedItem!.syncState == SyncState.confirmed
                      ? const Color(0xFF86EFAC)
                      : const Color(0xFFFCD34D),
                ),
                boxShadow: AppTheme.softShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _submittedItem!.syncState == SyncState.confirmed
                            ? const Color(0xFFF0FDF4)
                            : const Color(0xFFFFFBEB),
                      ),
                      child: Icon(
                        _submittedItem!.syncState == SyncState.confirmed
                            ? Icons.verified_rounded
                            : Icons.cloud_upload_rounded,
                        size: 32,
                        color: _submittedItem!.syncState == SyncState.confirmed
                            ? const Color(0xFF15803D)
                            : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _submittedItem!.syncState == SyncState.confirmed
                        ? 'Issue Confirmed'
                        : 'Saved Locally · Pending Sync',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 19),
                  ),
                  const SizedBox(height: 8),
                  Center(child: SyncStateBadge(state: _submittedItem!.syncState)),
                  const SizedBox(height: 12),
                  Text(
                    _submittedItem!.syncState == SyncState.confirmed
                        ? 'Reference ID: ${_submittedItem!.issueRef}'
                        : 'Your report is safely queued and will receive a reference ID once synced.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13.5,
                      color: AppTheme.mutedInk,
                      fontWeight: _submittedItem!.syncState == SyncState.confirmed
                          ? FontWeight.w700
                          : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Back to Room'),
                  ),
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: AppTheme.cardBorder),
                boxShadow: AppTheme.softShadow,
              ),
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
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                        ),
                        SyncStateBadge(state: _formState),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Category',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppTheme.ink),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final cat in kIssueCategories)
                          ChoiceChip(
                            avatar: Icon(
                              _categoryIcon(cat),
                              size: 16,
                              color: _category == cat ? Colors.white : AppTheme.mutedInk,
                            ),
                            label: Text(cat),
                            selected: _category == cat,
                            onSelected: (_) => setState(() => _category = cat),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: _notesCtrl,
                      minLines: 4,
                      maxLines: 6,
                      maxLength: 500,
                      decoration: const InputDecoration(
                        labelText: 'Notes',
                        hintText: 'Describe what needs attention (at least 5 characters)…',
                        alignLabelWithHint: true,
                      ),
                      validator: PhotoPermissionService.validateNotes,
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF6F9F8),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFD6E5E2)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.photo_camera_outlined,
                                  size: 18, color: AppTheme.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Photo Attachment (Optional)',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.ink,
                                  ),
                                ),
                              ),
                              Text(
                                photoService.state.label,
                                style: const TextStyle(fontSize: 11, color: AppTheme.mutedInk),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _onAttachPhotoPressed,
                            icon: const Icon(Icons.add_a_photo_outlined, size: 18),
                            label: Text(
                              _selectedAttachment == null ? 'Attach Photo' : 'Change Photo',
                            ),
                          ),
                          if (_permissionNotice != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFFDE68A)),
                              ),
                              child: Text(
                                _permissionNotice!,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF92400E)),
                              ),
                            ),
                          ],
                          if (_attachmentError != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF2F2),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: const Color(0xFFFECACA)),
                              ),
                              child: Text(
                                _attachmentError!,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF991B1B)),
                              ),
                            ),
                          ],
                          if (_selectedAttachment != null) ...[
                            const SizedBox(height: 10),
                            ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                              tileColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(color: AppTheme.cardBorder),
                              ),
                              leading: const Icon(Icons.image_rounded, color: AppTheme.primary),
                              title: Text(_selectedAttachment!.fileName,
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                              subtitle: Text(
                                '${_selectedAttachment!.mimeType} · ${_selectedAttachment!.readableSize}',
                                style: const TextStyle(fontSize: 11),
                              ),
                              trailing: IconButton(
                                tooltip: 'Remove photo',
                                icon: const Icon(Icons.close_rounded, size: 18),
                                onPressed: () => setState(() => _selectedAttachment = null),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: _submitting ? null : _submit,
                      icon: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.send_rounded, size: 19),
                      label: Text(
                        _selectedAttachment == null ? 'Submit Issue' : 'Submit Issue with Photo',
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
