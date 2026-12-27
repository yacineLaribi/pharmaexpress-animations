/// How the mascot looks. Both looks play the same states.
enum MascotLook {
  /// Official (character bible): the asymmetric mint glasses in every state. He lifts the binoculars only to search.
  glasses('glasses'),

  /// Alternative: the binoculars never leave his eyes, as in the first campaign visuals.
  binoculars('binoculars'),

  /// No glasses at all. Not an official look.
  openFace(null);

  const MascotLook(this.id);

  final String? id;
}

/// The situations the mascot can act out. [id] matches the key in `assets/rig.json`.
enum MascotState {
  /// Home screen, nothing in progress. (Addition: not in the pose brief.)
  idle('idle', 0),

  /// « Début de recherche »: raises the prescription and dashes off.
  start('start', 0.4),

  /// « Vers 10 s »: scans the neighbourhood with the binoculars.
  search('search', 0.2),

  /// « Vers 30 s »: leans into the screen with the magnifying glass.
  verify('verify', 2.4),

  /// « Vers 2 min »: wipes his forehead, determined smile.
  effort('effort', 1.2),

  /// « Recherche élargie »: flies, cape streaming.
  extend('extend', 0.5),

  /// « Aucun résultat »: shrugs with a sorry smile.
  empty('empty', 1.4),

  /// « Pas de connexion »: holds the two ends of an unplugged cable.
  offline('offline', 3.2),

  /// Medicine found. (Addition: not in the pose brief.)
  found('found', 0.4);

  const MascotState(this.id, this.stillTime);

  final String id;

  /// Most telling moment of the loop, shown when the user has reduced motion on.
  final double stillTime;

  /// The mascot's line for this state, as written in the pose brief.
  String get phrase => switch (this) {
        idle => 'Bonjour ! Prenez votre ordonnance en photo.',
        start => 'C’est parti, j’envoie votre demande !',
        search => 'Je fais le tour du quartier pour vous !',
        verify => 'Les pharmaciens vérifient leurs étagères…',
        effort => 'Ça prend un peu plus de temps, je ne lâche rien !',
        extend => 'Je vais voir un peu plus loin !',
        empty => 'Rien pour l’instant. On élargit la recherche ?',
        offline => 'Oups, je n’ai plus de réseau !',
        found => 'Trouvé ! Votre pharmacie vous attend.',
      };
}
