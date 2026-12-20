import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:contacts_manager/features/contacts/domain/entities/contact.dart';
import 'package:contacts_manager/features/contacts/presentation/providers/contacts_providers.dart';
import 'package:contacts_manager/features/contacts/presentation/widgets/contact_validators.dart';

class ContactFormPage extends ConsumerStatefulWidget {
  const ContactFormPage({
    super.key,
    this.contactId,
  });

  final String? contactId;

  bool get isEditing => contactId != null;

  @override
  ConsumerState<ContactFormPage> createState() => _ContactFormPageState();
}

class _ContactFormPageState extends ConsumerState<ContactFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _firstNameController = TextEditingController();
  final _lastNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _avatarUrlController = TextEditingController();

  bool _isSubmitting = false;
  bool _didPopulate = false;
  bool _hasSubmittedOnce = false;
  Contact? _originalContact;

  @override
  void dispose() {
    _firstNameController.dispose();
    _lastNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _avatarUrlController.dispose();
    super.dispose();
  }

  void _populateFrom(Contact contact) {
    if (_didPopulate) return;
    _didPopulate = true;
    _originalContact = contact;
    _firstNameController.text = contact.firstName;
    _lastNameController.text = contact.lastName;
    _emailController.text = contact.email;
    _phoneController.text = contact.phone;
    _avatarUrlController.text = contact.avatarUrl ?? '';
  }

  Future<void> _submit() async {
    // Guard synchronously before any await so rapid double-taps are ignored.
    if (_isSubmitting) return;

    setState(() {
      _hasSubmittedOnce = true;
    });

    final formState = _formKey.currentState;
    if (formState == null || !formState.validate()) {
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final firstName = _firstNameController.text.trim();
    final lastName = _lastNameController.text.trim();
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();
    final rawAvatar = _avatarUrlController.text.trim();
    final avatarUrl = rawAvatar.isEmpty ? null : rawAvatar;

    try {
      final actions = ref.read(contactsActionsProvider);
      if (widget.isEditing && _originalContact != null) {
        await actions.updateContact(
          _originalContact!.copyWith(
            firstName: firstName,
            lastName: lastName,
            email: email,
            phone: phone,
            avatarUrl: avatarUrl,
            clearAvatarUrl: avatarUrl == null,
          ),
        );
      } else {
        await actions.createContact(
          firstName: firstName,
          lastName: lastName,
          email: email,
          phone: phone,
          avatarUrl: avatarUrl,
        );
      }
      if (mounted) {
        context.pop();
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save contact. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isEditing) {
      final contactAsync = ref.watch(contactByIdProvider(widget.contactId!));
      return contactAsync.when(
        loading: () => Scaffold(
          appBar: AppBar(title: const Text('Edit contact')),
          body: const Center(child: CircularProgressIndicator()),
        ),
        error: (error, _) => Scaffold(
          appBar: AppBar(title: const Text('Edit contact')),
          body: const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Could not load contact for editing.',
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
        data: (contact) {
          if (contact == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Edit contact')),
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text(
                          'Contact not found',
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 16),
                        FilledButton.tonal(
                          onPressed: () {
                            if (context.canPop()) {
                              context.pop();
                            } else {
                              context.go('/');
                            }
                          },
                          child: const Text('Back to contacts'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }

          _populateFrom(contact);
          return _buildFormScaffold(title: 'Edit contact');
        },
      );
    }

    return _buildFormScaffold(title: 'New contact');
  }

  Widget _buildFormScaffold({required String title}) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Form(
            key: _formKey,
            autovalidateMode: _hasSubmittedOnce
                ? AutovalidateMode.onUserInteraction
                : AutovalidateMode.disabled,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _firstNameController,
                  enabled: !_isSubmitting,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'First name *',
                  ),
                  validator: validateFirstName,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _lastNameController,
                  enabled: !_isSubmitting,
                  textInputAction: TextInputAction.next,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Last name',
                  ),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailController,
                  enabled: !_isSubmitting,
                  textInputAction: TextInputAction.next,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(
                    labelText: 'Email *',
                  ),
                  validator: validateEmail,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _phoneController,
                  enabled: !_isSubmitting,
                  textInputAction: TextInputAction.next,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone *',
                  ),
                  validator: validatePhone,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _avatarUrlController,
                  enabled: !_isSubmitting,
                  textInputAction: TextInputAction.done,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(
                    labelText: 'Avatar URL (optional)',
                  ),
                  onFieldSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 24),
                FilledButton(
                  onPressed: _isSubmitting ? null : _submit,
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Save'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
