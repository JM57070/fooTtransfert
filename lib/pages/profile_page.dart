import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../theme/app_colors.dart';
import '../widgets/common_widgets.dart';

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key, required this.client});

  final SupabaseClient client;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  User? _user;
  Future<Map<String, dynamic>?>? _profileFuture;
  StreamSubscription<AuthState>? _authSubscription;

  @override
  void initState() {
    super.initState();
    _user = widget.client.auth.currentUser;
    if (_user != null) _profileFuture = _loadProfile(_user!.id);
    _authSubscription = widget.client.auth.onAuthStateChange.listen((state) {
      final user = state.session?.user ?? widget.client.auth.currentUser;
      if (mounted) {
        setState(() {
          _user = user;
          _profileFuture = user == null ? null : _loadProfile(user.id);
        });
      }
    });
  }

  Future<Map<String, dynamic>?> _loadProfile(String userId) async {
    return await widget.client
        .from('profiles')
        .select('display_name,is_premium,premium_until')
        .eq('id', userId)
        .maybeSingle();
  }

  @override
  void dispose() {
    _authSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      children: [
        const PageHeading(
          eyebrow: 'ESPACE PERSONNEL',
          title: 'Mon profil',
          subtitle: 'Vos préférences et votre activité FooTransfert.',
        ),
        const SizedBox(height: 20),
        if (_user == null)
          _AuthPanel(client: widget.client)
        else
          _SignedInProfile(
            client: widget.client,
            user: _user!,
            profileFuture: _profileFuture!,
          ),
        const SizedBox(height: 18),
        const SectionHeading(title: 'Mes préférences'),
        const SizedBox(height: 8),
        _ProfileOption(
          icon: Icons.notifications_none_rounded,
          title: 'Notifications des matchs',
          onTap: () => showMessage(
            context,
            'Les notifications seront configurables prochainement.',
          ),
        ),
        _ProfileOption(
          icon: Icons.favorite_border_rounded,
          title: 'Mes équipes favorites',
          onTap: () => showMessage(
            context,
            'Ajoutez vos équipes favorites depuis la page Matchs.',
          ),
        ),
        _ProfileOption(
          icon: Icons.shield_outlined,
          title: 'Jeu responsable',
          onTap: () => showMessage(
            context,
            'Les pronostics sont des estimations, pas des garanties.',
          ),
        ),
        const SizedBox(height: 18),
        Panel(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.info_outline_rounded, color: AppColors.green),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Les comptes et profils sont gérés par Supabase. Les notifications et les données de démonstration seront connectées dans une prochaine étape.',
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: 12,
                    height: 1.45,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AuthPanel extends StatefulWidget {
  const _AuthPanel({required this.client});

  final SupabaseClient client;

  @override
  State<_AuthPanel> createState() => _AuthPanelState();
}

class _AuthPanelState extends State<_AuthPanel> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _displayNameController = TextEditingController();
  bool _isSignUp = false;
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _message;
  bool _messageIsError = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _displayNameController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _message = null;
    });

    try {
      if (_isSignUp) {
        final response = await widget.client.auth.signUp(
          email: _emailController.text.trim(),
          password: _passwordController.text,
          data: {'display_name': _displayNameController.text.trim()},
        );
        if (response.session == null && mounted) {
          setState(() {
            _message =
                'Compte créé. Vérifie ton adresse e-mail pour le confirmer.';
            _messageIsError = false;
          });
        }
      } else {
        await widget.client.auth.signInWithPassword(
          email: _emailController.text.trim(),
          password: _passwordController.text,
        );
      }
    } on AuthException catch (error) {
      if (mounted) {
        setState(() {
          _message = error.message;
          _messageIsError = true;
        });
      }
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          _message = 'Connexion impossible : $error';
          _messageIsError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(18),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isSignUp ? 'Créer un compte' : 'Connexion',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 5),
            Text(
              _isSignUp
                  ? 'Retrouve tes favoris sur tous tes appareils.'
                  : 'Connecte-toi pour retrouver tes favoris.',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            if (_isSignUp) ...[
              TextFormField(
                controller: _displayNameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nom affiché',
                  prefixIcon: Icon(Icons.person_outline_rounded),
                ),
                validator: (value) {
                  final name = value?.trim() ?? '';
                  if (name.isEmpty) return 'Saisis un nom affiché.';
                  if (name.length > 80) return 'Maximum 80 caractères.';
                  return null;
                },
              ),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(
                labelText: 'Adresse e-mail',
                prefixIcon: Icon(Icons.mail_outline_rounded),
              ),
              validator: (value) {
                final email = value?.trim() ?? '';
                if (!email.contains('@') ||
                    email.startsWith('@') ||
                    email.endsWith('@')) {
                  return 'Saisis une adresse e-mail valide.';
                }
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _passwordController,
              obscureText: _obscurePassword,
              autofillHints: _isSignUp
                  ? const [AutofillHints.newPassword]
                  : const [AutofillHints.password],
              decoration: InputDecoration(
                labelText: 'Mot de passe',
                prefixIcon: const Icon(Icons.lock_outline_rounded),
                suffixIcon: IconButton(
                  tooltip: _obscurePassword
                      ? 'Afficher le mot de passe'
                      : 'Masquer le mot de passe',
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                ),
              ),
              validator: (value) {
                if ((value ?? '').length < 8) {
                  return 'Utilise au moins 8 caractères.';
                }
                return null;
              },
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(
                _message!,
                style: TextStyle(
                  color: _messageIsError
                      ? const Color(0xFFFF7B7B)
                      : AppColors.green,
                  fontSize: 12,
                ),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: _isLoading ? null : _submit,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.green,
                  foregroundColor: AppColors.background,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                child: _isLoading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.background,
                        ),
                      )
                    : Text(_isSignUp ? 'Créer mon compte' : 'Se connecter'),
              ),
            ),
            Align(
              alignment: Alignment.center,
              child: TextButton(
                onPressed: _isLoading
                    ? null
                    : () => setState(() {
                        _isSignUp = !_isSignUp;
                        _message = null;
                      }),
                child: Text(
                  _isSignUp
                      ? 'J’ai déjà un compte · Se connecter'
                      : 'Nouveau sur FooTransfert ? Créer un compte',
                  style: const TextStyle(color: AppColors.green, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SignedInProfile extends StatelessWidget {
  const _SignedInProfile({
    required this.client,
    required this.user,
    required this.profileFuture,
  });

  final SupabaseClient client;
  final User user;
  final Future<Map<String, dynamic>?> profileFuture;

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(18),
      child: FutureBuilder<Map<String, dynamic>?>(
        future: profileFuture,
        builder: (context, snapshot) {
          final profile = snapshot.data;
          final displayName = profile?['display_name'] as String?;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const CircleAvatar(
                    radius: 25,
                    backgroundColor: AppColors.raised,
                    child: Icon(
                      Icons.person_rounded,
                      color: AppColors.green,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          displayName?.isNotEmpty == true
                              ? displayName!
                              : (user.email ?? 'Supporter Foo'),
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user.email ?? 'Compte FooTransfert',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.science_outlined, color: AppColors.green),
                ],
              ),
              if (snapshot.hasError) ...[
                const SizedBox(height: 12),
                Text(
                  'Profil inaccessible : ${snapshot.error}',
                  style: const TextStyle(
                    color: Color(0xFFFF7B7B),
                    fontSize: 12,
                  ),
                ),
              ] else if (snapshot.connectionState ==
                  ConnectionState.waiting) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(
                  minHeight: 2,
                  color: AppColors.green,
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  const LiveBadge(label: 'ACCÈS PILOTE'),
                  const Spacer(),
                  TextButton.icon(
                    onPressed: () async {
                      try {
                        await client.auth.signOut();
                      } on AuthException catch (error) {
                        if (context.mounted) {
                          showMessage(context, error.message);
                        }
                      } on Exception catch (error) {
                        if (context.mounted) {
                          showMessage(
                            context,
                            'Déconnexion impossible : $error',
                          );
                        }
                      }
                    },
                    icon: const Icon(Icons.logout_rounded, size: 16),
                    label: const Text('Déconnexion'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ProfileOption extends StatelessWidget {
  const _ProfileOption({
    required this.icon,
    required this.title,
    required this.onTap,
  });
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: Icon(icon, color: AppColors.green),
      title: Text(
        title,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
    );
  }
}
