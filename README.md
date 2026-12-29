# FooTransfert

Prototype Flutter multiplateforme pour suivre les matchs, consulter des tendances statistiques et explorer l’impact estimé des transferts.

## Lancer l’application

```powershell
flutter pub get
flutter run -d chrome
```

Pour les autres plateformes, utilisez `flutter run` depuis un environnement configuré pour Android ou iOS.

## Écrans inclus

- Accueil et sélection de matchs
- Calendrier, filtres et favoris
- Actualités de transferts et fiche d’analyse d’impact
- Statistiques de démonstration
- Connexion, inscription et profil Supabase
- Matchs et favoris lus depuis Supabase

Les écrans Accueil, Transferts et Stats contiennent encore des données de démonstration. La liste des matchs, les favoris et le profil utilisent Supabase; les flux sportifs ne sont pas encore alimentés par un fournisseur externe.

## Configuration Flutter / Supabase

`lib/supabase_config.dart` contient l’URL du projet et sa clé publishable. Cette clé est destinée à l’application cliente; les règles RLS protègent les données. Ne mets jamais une clé `service_role` dans Flutter.

L’application propose connexion par e-mail, création de compte, lecture du profil et déconnexion. Les inscriptions peuvent nécessiter une confirmation e-mail selon les réglages Auth du projet. Les matchs et favoris restent vides tant que des données sportives ne sont pas insérées.

## Base Supabase

La migration de référence est [`supabase/migrations/20261228170000_initial_schema.sql`](./supabase/migrations/20261228170000_initial_schema.sql). Elle crée le schéma initial, les politiques RLS, les profils à l’inscription et les tables `experts` / `expert_picks`. La vue `expert_performance` calcule le taux de réussite à partir des pronostics réglés.

Cette migration initiale est destinée à un projet Supabase neuf. Si le script `documentation/base de sonne.sql` a déjà été exécuté sur le projet, ne lance pas cette migration telle quelle : il faut d’abord préparer une migration de mise à niveau qui conserve les données.

Pour tester la migration dans une instance Supabase locale, utilise Docker et la [Supabase CLI](https://supabase.com/docs/guides/cli) :

```powershell
npx --yes supabase@latest start
npx --yes supabase@latest db reset
```

`db reset` réinitialise uniquement la base **locale** et rejoue les migrations. Pour appliquer les nouvelles migrations au projet hébergé déjà lié :

```powershell
npx --yes supabase@latest db push --remote
```

Les clients peuvent lire les données sportives publiées et gérer leurs favoris. Les écritures sportives, la publication des pronostics d’experts, leurs résultats et les champs premium restent réservés au backend.
