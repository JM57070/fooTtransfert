import '../models/transfer.dart';

const demoTransfers = [
  Transfer(
    player: 'Noah Diallo',
    initials: 'ND',
    position: 'Milieu offensif',
    date: 'Aujourd’hui',
    from: 'Lyon',
    to: 'Marseille',
    fee: '€ 28 M',
    status: 'Officiel',
    impactLabel: 'Création offensive',
    impactScore: '+18%',
    impactValue: 0.72,
    analysis:
        'Profil créatif et volume de passes vers l’avant élevés. Dans ce scénario de démonstration, son arrivée renforce la création entre les lignes et apporte une option supplémentaire sur coups de pied arrêtés.',
  ),
  Transfer(
    player: 'Ethan Costa',
    initials: 'EC',
    position: 'Ailier droit',
    date: 'Hier',
    from: 'Porto',
    to: 'Arsenal',
    fee: '€ 42 M',
    status: 'Signé',
    impactLabel: 'Menace sur les ailes',
    impactScore: '+12%',
    impactValue: 0.58,
    analysis:
        'Un ailier capable de prendre la profondeur peut étirer les blocs défensifs. L’effet dépendra du temps d’adaptation et de la complémentarité avec les joueurs déjà en place.',
  ),
  Transfer(
    player: 'Lucas Morel',
    initials: 'LM',
    position: 'Défenseur central',
    date: 'Il y a 2 jours',
    from: 'Monaco',
    to: 'Inter',
    fee: '€ 19 M',
    status: 'Officiel',
    impactLabel: 'Solidité défensive',
    impactScore: '+9%',
    impactValue: 0.43,
    analysis:
        'Ce transfert fictif illustre un renfort de profondeur en défense. La contribution estimée porte surtout sur la rotation de l’effectif et la couverture des absences.',
  ),
];
