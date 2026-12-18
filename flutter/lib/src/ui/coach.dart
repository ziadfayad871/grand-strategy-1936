// The five-step coach: the same five steps the WebView build walks a new player
// through, advanced by the action itself rather than by pressing Next.
import 'package:flutter/material.dart';

import 'game_controller.dart';
import 'screens.dart';
import 'strings.dart';

class CoachStep {
  const CoachStep(this.title, this.body, this.hint);
  final String title;
  final String body;
  final String hint;
}

const List<CoachStep> kCoachArabic = <CoachStep>[
  CoachStep('اختار بلدك', 'دوس على بلدك في الخريطة عشان تلعب بيها.', 'ابدأ'),
  CoachStep('دوس على ولاية', 'دوس على أي ولاية تشوف كارتاها وأرقامها.', 'الولاية'),
  CoachStep('جنّد وحرّك', 'جنّد جيش من الولاية، وبعدين اختار الجيش ودوس على ولاية تانية تحرّكه.', 'الجيش'),
  CoachStep('الحرب والسلام', 'افتح شاشة الحرب من فوق عشان تشوف النقاط والشروط.', 'الحرب'),
  CoachStep('احفظ', 'احفظ اللعبة من علامة الحفظ فوق، عشان ترجع تكمل بعدين.', 'الحفظ'),
];

const List<CoachStep> kCoachEnglish = <CoachStep>[
  CoachStep('Pick your country', 'Tap your country on the map to play it.', 'Start'),
  CoachStep('Tap a province', 'Tap any province to open its card and its numbers.', 'Province'),
  CoachStep('Recruit and march', 'Recruit an army in a province, then pick the army and tap another province to march.', 'Army'),
  CoachStep('War and peace', 'Open the war screen from the top bar to see the score and the terms.', 'War'),
  CoachStep('Save', 'Save from the save mark at the top so you can come back to it.', 'Save'),
];

/// Where the coach is: which step, and whether it is running at all.
class CoachState {
  int step = 0;
  bool running = false;
  bool finished = false;

  List<CoachStep> steps(bool arabic) => arabic ? kCoachArabic : kCoachEnglish;

  void start() {
    step = 0;
    running = true;
  }

  void advanceTo(int target) {
    if (!running) return;
    if (target <= step) return;
    step = target;
    if (step >= 5) {
      running = false;
      finished = true;
    }
  }

  void skip() {
    running = false;
    finished = true;
  }
}

/// The coach card: the step, its counter in digits, and the two ways out.
class CoachCard extends StatelessWidget {
  const CoachCard({
    super.key,
    required this.controller,
    required this.text,
    required this.coach,
  });
  final GameController controller;
  final L text;
  final CoachState coach;

  @override
  Widget build(BuildContext context) {
    final List<CoachStep> steps = coach.steps(controller.arabic);
    final int index = coach.step.clamp(0, steps.length - 1);
    final CoachStep step = steps[index];
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 360),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
        decoration: BoxDecoration(
          color: kPanelHigh,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: kAccent),
          boxShadow: const <BoxShadow>[
            BoxShadow(color: Color(0x77000000), blurRadius: 16, offset: Offset(0, 6)),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Row(
              children: <Widget>[
                // digits and a slash, always left to right, even inside Arabic
                Text('${index + 1} / ${steps.length}', style: ink(11, color: kAccent)),
                const SizedBox(width: 8),
                Expanded(
                  child: Directionality(
                    textDirection: text.direction,
                    child: Text(step.title, style: ink(14, weight: FontWeight.w700)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Directionality(
              textDirection: text.direction,
              child: Text(step.body, style: ink(12, color: kInk)),
            ),
            const SizedBox(height: 8),
            Row(
              children: <Widget>[
                TextButton(
                  onPressed: () {
                    coach.skip();
                    controller.notifyListeners();
                  },
                  child: Text(text.pick('تخطي', 'Skip'), style: ink(12, color: kInkDim)),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () {
                    coach.advanceTo(index + 1);
                    controller.notifyListeners();
                  },
                  child: Text(text.pick('التالي', 'Next'), style: ink(12, color: kAccent)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
