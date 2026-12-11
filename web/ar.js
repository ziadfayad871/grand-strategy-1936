/* Arabic for the whole interface, in one place.
   Two jobs, done on whatever the screen renders:
   1. a text node whose English sentence is in the dictionary becomes its Arabic sentence;
   2. every Latin run inside an Arabic sentence is isolated left-to-right, so a full stop never jumps to the
      front of the line and a number never reverses.
   The dictionary is the single list to complete; anything missing stays English and shows up in the audit. */
(function (global) {
  'use strict';

  var WORDS = {
    // --- panels and their tabs
    'Economy': 'الاقتصاد', 'Economy & Finance': 'الاقتصاد والمالية', 'Provinces': 'الولايات',
    'Military': 'الجيش', 'Armed Forces': 'القوات المسلحة', 'Diplomacy': 'الدبلوماسية',
    'Government': 'الحكومة', 'Politics': 'السياسة', 'Statistics': 'الإحصاءات',
    'Leaders & Ministers': 'القادة والوزراء', 'World & Maps': 'العالم والخرايط', 'Research': 'البحث',
    'Navy': 'البحرية', 'Air Force': 'القوات الجوية', 'Intelligence': 'المخابرات',
    'Treasury': 'الخزانة', 'Budget': 'الميزانية', 'Manpower': 'القوى البشرية', 'Stability': 'الاستقرار',
    'Exhaustion': 'الإجهاد', 'Food': 'الغذاء', 'Goods': 'السلع', 'Reputation': 'السمعة',
    'Tax rate': 'نسبة الضريبة', 'Armies': 'الجيوش', 'Men': 'الجنود', 'Tanks': 'الدبابات',
    'Aircraft': 'الطائرات', 'Ships': 'السفن', 'Morale': 'المعنويات', 'Supply': 'الإمداد',
    'Naval supply': 'الإمداد البحري', 'Air readiness': 'الجاهزية الجوية',
    'Nuclear Weapons': 'الأسلحة النووية', 'Programme': 'البرنامج', 'Progress': 'التقدم',
    'Factories': 'المصانع', 'Cost': 'التكلفة', 'Ready at': 'جاهز في', 'Month': 'الشهر',
    'Army': 'الجيش', 'Air': 'الجوية', 'Details': 'التفاصيل', 'Overview': 'نظرة عامة',
    'History': 'التاريخ', 'Close': 'إغلاق', 'Nothing to split yet.': 'مفيش حاجة تتقسم لسه.',
    // --- the numbers panel
    'What do these numbers mean': 'الأرقام دي معناها إيه',
    'Your money in the treasury. It grows from taxes paid by the provinces you hold and shrinks from army upkeep.':
      'فلوسك في الخزانة. بتزيد من الضرايب اللي بتدفعها الولايات اللي تحت إيدك، وبتقل من نفقات الجيش.',
    'The men you can recruit. It grows every month from the people of your provinces, and every new army draws on it.':
      'الرجالة اللي تقدر تجندها. بتزيد كل شهر من سكان ولاياتك، وكل جيش جديد بيسحب منها.',
    'The provinces you really hold, not the ones you claim.':
      'الولايات اللي فعلًا تحت إيدك، مش اللي بتدّعيها.',
    'How calm the country is, out of 100. When it falls, unrest rises and provinces can slip out of your hands.':
      'مدى هدوء البلد من 100. لما تقل، الاضطرابات بتزيد وولايات ممكن تفلت من إيدك.',
    'How tired the country is of war, out of 100. High exhaustion costs stability and income.':
      'قد إيه البلد تعبت من الحرب من 100. الإجهاد العالي بيكلفك استقرار ودخل.',
    // --- sheets seen on the phone
    'A mission costs 50 from the treasury, runs against the nation you pick, and can be exposed.':
      'المهمة بتكلف 50 من الخزانة، وبتتنفذ ضد الدولة اللي تختارها، وممكن تنكشف.',
    'Spy': 'جاسوس', 'Quiet': 'هادئ',
    'Pick a province with an air base of yours, then form a wing.':
      'اختار ولاية فيها قاعدة جوية بتاعتك، وبعدين شكّل سرب.',
    'Blockade on you': 'حصار عليك', 'Your fleets (0)': 'أسطولك (0)',
    'You have no fleet at sea.': 'مفيش أسطول ليك في البحر.',
    'You have no fleet at sea': 'مفيش أسطول ليك في البحر'
  };

  var LATIN = /[A-Za-z]/;
  var ISOLATED = /^bdi$/i;   // only an island is left alone: every other element's text is fair game

  function arabicWords() { return WORDS; }

  function translateText(text) {
    var trimmed = text.trim();
    if (!trimmed) return null;
    if (Object.prototype.hasOwnProperty.call(WORDS, trimmed)) return WORDS[trimmed];
    return null;
  }

  // Latin runs inside an Arabic sentence are islands: they keep their own order and their punctuation
  function isolate(text) {
    if (!LATIN.test(text)) return null;
    var parts = text.split(/([A-Za-z0-9][A-Za-z0-9 .,:%+\-/()'’]*)/);
    var out = '';
    for (var i = 0; i < parts.length; i++) {
      var part = parts[i];
      if (i % 2 === 1) out += '<bdi dir="ltr">' + part.replace(/[<>&]/g, function (c) {
        return { '<': '&lt;', '>': '&gt;', '&': '&amp;' }[c];
      }) + '</bdi>';
      else out += part.replace(/[<>&]/g, function (c) {
        return { '<': '&lt;', '>': '&gt;', '&': '&amp;' }[c];
      });
    }
    return out;
  }

  function pass(root) {
    if (!root || global.document.documentElement.getAttribute('lang') !== 'ar') return;
    var walker = global.document.createTreeWalker(root, 4 /* SHOW_TEXT */, null);
    var nodes = [];
    while (walker.nextNode()) nodes.push(walker.currentNode);
    for (var i = 0; i < nodes.length; i++) {
      var node = nodes[i];
      var parent = node.parentNode;
      if (!parent || ISOLATED.test(parent.nodeName)) continue;
      var arabic = translateText(node.nodeValue);
      if (arabic) { node.nodeValue = arabic; continue; }
      var html = isolate(node.nodeValue);
      if (html && html !== node.nodeValue) {
        var holder = global.document.createElement('span');
        holder.innerHTML = html;
        parent.replaceChild(holder, node);
      }
    }
    var attrs = ['title', 'aria-label', 'data-tip', 'placeholder'];
    var elements = root.querySelectorAll ? root.querySelectorAll('*') : [];
    for (var j = 0; j < elements.length; j++) {
      for (var k = 0; k < attrs.length; k++) {
        var value = elements[j].getAttribute && elements[j].getAttribute(attrs[k]);
        if (!value) continue;
        var hit = translateText(value.split('|')[0]);
        if (hit) elements[j].setAttribute(attrs[k], hit + (value.indexOf('|') >= 0 ? '|' + value.split('|').slice(1).join('|') : ''));
      }
    }
  }

  global.GSAr = { pass: pass, words: arabicWords };

  function watch() {
    var observer = new global.MutationObserver(function (records) {
      if (global.document.documentElement.getAttribute('lang') !== 'ar') return;
      for (var i = 0; i < records.length; i++) {
        for (var j = 0; j < records[i].addedNodes.length; j++) {
          var node = records[i].addedNodes[j];
          if (node.nodeType === 1) pass(node);
        }
      }
    });
    observer.observe(global.document.body, { childList: true, subtree: true });
  }

  if (global.document.readyState === 'loading') global.document.addEventListener('DOMContentLoaded', watch);
  else watch();
})(window);
