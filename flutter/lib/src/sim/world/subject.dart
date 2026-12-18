// Port of src/GrandStrategy.Sim/World/Subject.cs (SubjectKind is in sim_model.dart).
class Subjects {
  static const int count = 3;
  static const int noOverlord = 255;
  static const int demandCost = 60;
  static const List<String> namesArabic = ['Independent', 'Subject', 'Protectorate'];

  static bool isValid(int kind) => kind >= 0 && kind < count;

  static double tributeShare(int kind) {
    if (kind == 1) return 0.25;
    if (kind == 2) return 0.10;
    return 0.0;
  }

  static bool fightsForOverlord(int kind) => kind == 1;

  static String nameArabicOf(int kind) => isValid(kind) ? namesArabic[kind] : namesArabic[0];

  static String explain(int kind) {
    if (kind == 1) return 'pays 25% of its income and fights with its overlord';
    if (kind == 2) return 'pays 10% of its income and keeps its own wars';
    return 'Independent, pays nobody';
  }
}
