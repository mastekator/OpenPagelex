import 'dart:math';

import 'package:flutter/cupertino.dart';

/// Every color in the app. Names match the design document, section 6.
class AppColors {
  const AppColors({
    required this.brightness,
    required this.bg,
    required this.bgWork,
    required this.surf,
    required this.sheet,
    required this.field,
    required this.ink,
    required this.ink2,
    required this.line,
    required this.hair,
    required this.edge,
    required this.track,
    required this.trackCard,
    required this.off,
    required this.pri,
    required this.onPri,
    required this.lip,
    required this.link,
    required this.onLink,
    required this.linkSoft,
    required this.hint,
    required this.good,
    required this.onGood,
    required this.bad,
    required this.onBad,
    required this.danger,
    required this.warn,
    required this.warnSoft,
    required this.mark,
    required this.onMark,
    required this.key,
    required this.keyDown,
    required this.talkMark,
    required this.talk1,
    required this.talk2,
    required this.talkNow,
    required this.spill,
    required this.spillLo,
    required this.spark,
    required this.blot,
    required this.blotLo,
    required this.pink,
    required this.pinkLo,
    required this.amber,
    required this.amberLo,
    required this.onBlot,
    required this.glass,
    required this.scrim,
    required this.rim,
    required this.gloss,
    required this.inkCovered,
    required this.inkLearned,
    required this.hollow,
    required this.air,
    required this.glint,
    required this.shadow,
    required this.shadowButton,
  });

  final Brightness brightness;

  /// Page of study screens and of work screens.
  final Color bg, bgWork;

  /// Cards and groups; sheets and dialogs; text fields.
  final Color surf, sheet, field;

  /// Main and secondary text.
  final Color ink, ink2;

  /// Field borders, group dividers, card outline (transparent in light).
  final Color line, hair, edge;

  /// Empty part of a tube with ink, on a page and on a card; disabled button.
  final Color track, trackCard, off;

  /// Main button, its text and its lower lip.
  final Color pri, onPri, lip;
  final Color link, onLink, linkSoft;

  /// Plate of a hint with a button.
  final Color hint;
  final Color good, onGood, bad, onBad;

  /// Deletion and field errors.
  final Color danger;

  /// "The AI is not sure".
  final Color warn, warnSoft;

  /// Highlighted word in a text.
  final Color mark, onMark;

  /// The outline and the lower edge of a word that can be pressed, and its face under a finger.
  final Color key, keyDown;

  /// The same in a bubble of a dialogue; the bubbles of who talks first and of the other one.
  final Color talkMark, talk1, talk2;

  /// The outline of the bubble that sounds.
  final Color talkNow;

  /// Ink over a text that is not to be seen yet, and its lower edge.
  final Color spill, spillLo;

  /// Ink in the place of a missing word.
  final Color spark;
  final Color blot, blotLo, pink, pinkLo, amber, amberLo;
  final Color onBlot;

  /// Bottom menu material; dimming under sheets; light upper rim of the main button.
  final Color glass, scrim, rim;

  /// Soft light on the ink in a tube.
  final Color gloss;

  /// The tube of a lesson: the ink of the covered words and of the learned ones, the empty glass,
  /// the rim of a bubble of air and the bright point on it.
  final Color inkCovered, inkLearned, hollow, air, glint;
  final BoxShadow shadow, shadowButton;
}

const lightColors = AppColors(
  brightness: Brightness.light,
  bg: Color(0xFFC4EAFF),
  bgWork: Color(0xFFEAF6FD),
  surf: Color(0xFFFFFFFF),
  sheet: Color(0xFFFFFFFF),
  field: Color(0xFFFFFFFF),
  ink: Color(0xFF14204F),
  ink2: Color(0xFF3F4C82),
  line: Color(0xFF5F76C0),
  hair: Color(0xFFD3DEF2),
  edge: Color(0x00000000),
  track: Color(0xFF8CC6EA),
  trackCard: Color(0xFF8CC6EA),
  off: Color(0xFFD3DEF2),
  pri: Color(0xFFFF7B2E),
  onPri: Color(0xFF2A1000),
  lip: Color(0xFFD95200),
  link: Color(0xFF1E4AC9),
  onLink: Color(0xFFFFFFFF),
  linkSoft: Color(0xFFDFE9FF),
  hint: Color(0xFFDFE9FF),
  good: Color(0xFFA9EFC0),
  onGood: Color(0xFF14204F),
  bad: Color(0xFFFFBFD2),
  onBad: Color(0xFF14204F),
  danger: Color(0xFFB0103F),
  warn: Color(0xFF7A4300),
  warnSoft: Color(0xFFFFE6BD),
  mark: Color(0xFFFFDF85),
  onMark: Color(0xFF2A1000),
  key: Color(0xFFA86500),
  keyDown: Color(0xFFF5B52E),
  talkMark: Color(0xFFFFDF85),
  talk1: Color(0xFFFFFFFF),
  talk2: Color(0xFFFFE8F1),
  talkNow: Color(0xFF1E4AC9),
  spill: Color(0xFF7099FA),
  spillLo: Color(0xFF4F78E2),
  spark: Color(0xFF2F66F6),
  blot: Color(0xFF2F66F6),
  blotLo: Color(0xFF1B45BE),
  pink: Color(0xFFFF7FB2),
  pinkLo: Color(0xFFD9508A),
  amber: Color(0xFFFFB52E),
  amberLo: Color(0xFFDE8B00),
  onBlot: Color(0xFFFFFFFF),
  glass: Color.from(alpha: .48, red: 1, green: 1, blue: 1),
  scrim: Color.fromRGBO(12, 20, 60, .46),
  rim: Color.fromRGBO(255, 255, 255, .38),
  gloss: Color.fromRGBO(255, 255, 255, .34),
  inkCovered: Color(0xFF6089F0),
  inkLearned: Color(0xFF173798),
  hollow: Color(0xFFEAF6FD),
  air: Color(0xFFEAF6FD),
  glint: Color(0xFFFFFFFF),
  shadow: BoxShadow(
    color: Color.fromRGBO(20, 32, 79, .22),
    offset: Offset(0, 8),
    blurRadius: 24,
  ),
  shadowButton: BoxShadow(
    color: Color.fromRGBO(20, 32, 79, .4),
    offset: Offset(0, 8),
    blurRadius: 16,
    spreadRadius: -6,
  ),
);

const darkColors = AppColors(
  brightness: Brightness.dark,
  bg: Color(0xFF17215C),
  bgWork: Color(0xFF121A4A),
  surf: Color(0xFF304099),
  sheet: Color(0xFF25327F),
  field: Color(0xFF17215C),
  ink: Color(0xFFF3F6FF),
  ink2: Color(0xFFC9D3FC),
  line: Color(0xFF8595EA),
  hair: Color(0xFF5163BE),
  edge: Color(0xFF8595EA),
  track: Color(0xFF3A4AA8),
  trackCard: Color(0xFF17215C),
  off: Color(0xFF3A4AA8),
  pri: Color(0xFFFF9149),
  onPri: Color(0xFF2A1000),
  lip: Color(0xFFC9540F),
  link: Color(0xFFB4C6FF),
  onLink: Color(0xFF121A4A),
  linkSoft: Color(0xFF3D4FB4),
  hint: Color(0xFF25327F),
  good: Color(0xFF14695A),
  onGood: Color(0xFFFFFFFF),
  bad: Color(0xFF8F2B60),
  onBad: Color(0xFFFFFFFF),
  danger: Color(0xFFFFB5C9),
  warn: Color(0xFFFFD08A),
  warnSoft: Color(0xFF5A3A3E),
  mark: Color(0xFF57456E),
  onMark: Color(0xFFFFE3A8),
  key: Color(0xFFE0B25E),
  keyDown: Color(0xFF3A2D50),
  talkMark: Color(0xFF121A4A),
  talk1: Color(0xFF304099),
  talk2: Color(0xFF4B2F6E),
  talkNow: Color(0xFFF3F6FF),
  spill: Color(0xFF6B86EE),
  spillLo: Color(0xFF4A63CC),
  spark: Color(0xFF8FB0FF),
  blot: Color(0xFF3F6DEE),
  blotLo: Color(0xFF2F55CC),
  pink: Color(0xFFFF7FB2),
  pinkLo: Color(0xFFD9508A),
  amber: Color(0xFFFFB52E),
  amberLo: Color(0xFFDE8B00),
  onBlot: Color(0xFFFFFFFF),
  glass: Color.fromRGBO(34, 46, 120, .68),
  scrim: Color.fromRGBO(5, 8, 32, .66),
  rim: Color.fromRGBO(255, 255, 255, .38),
  gloss: Color.fromRGBO(255, 255, 255, .5),
  inkCovered: Color(0xFF7E96F4),
  inkLearned: Color(0xFFB5ECFF),
  hollow: Color(0xFF17215C),
  air: Color.fromRGBO(23, 33, 92, .62),
  glint: Color(0xFFFFFFFF),
  shadow: BoxShadow(
    color: Color.fromRGBO(3, 6, 30, .6),
    offset: Offset(0, 8),
    blurRadius: 28,
  ),
  shadowButton: BoxShadow(
    color: Color.fromRGBO(3, 6, 30, .6),
    offset: Offset(0, 8),
    blurRadius: 16,
    spreadRadius: -6,
  ),
);

/// Gives the current color table to everything below it.
class AppTheme extends InheritedWidget {
  const AppTheme({super.key, required this.colors, required super.child});

  final AppColors colors;

  static AppColors of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppTheme>()!.colors;

  @override
  bool updateShouldNotify(AppTheme oldWidget) => colors != oldWidget.colors;
}

/// Faces of the blots, the same in both themes.
abstract final class FaceColors {
  static const ink = Color(0xFF1B0A2A), shine = Color(0xFFFFFFFF);
  static const tongue = Color(0xFFFF8FA8);
}

/// Under the transparent parts of a photo.
const photoPaper = Color(0xFFFFFFFF);

/// Springs: k is stiffness, c is damping, mass is 1.
/// For the blots the unit of length is 1/120 of the width of the blot.
abstract final class Springs {
  static const move = (k: 140.0, c: 17.0), size = (k: 120.0, c: 14.0);
  static const face = (k: 260.0, c: 27.0), jump = (k: 180.0, c: 10.0);

  /// [near] ties each point of the outline to its neighbours.
  static const ring = (k: 170.0, c: 9.0, near: 500.0);

  /// The big button, in points: how deep it is pressed and its soft edge.
  static const press = (k: 900.0, c: 42.0);
  static const skin = (k: 420.0, c: 15.0, near: 900.0);

  /// The color of an answer that spreads from the finger.
  static const spill = (k: 46.0, c: 12.0, near: 60.0);

  /// The upper edge of a panel that has just come.
  static const brim = (k: 260.0, c: 15.0);

  /// The edge of a tube that fills and how it stretches.
  static const tubeFront = (k: 70.0, c: 12.0), tubeNose = (k: 240.0, c: 15.0);

  /// The drop between two places: its front edge runs ahead, the back one catches up.
  static const dropLead = (k: 460.0, c: 36.0), dropTrail = (k: 210.0, c: 25.0);

  /// The mark of the level of a word: it grows, or flows calmly. The ink in the tube of a lesson.
  static const levelUp = (k: 180.0, c: 11.0), level = (k: 90.0, c: 19.0);
  static const trail = (k: 60.0, c: 14.0);

  /// The ink in the tube of a lesson leans with the phone; its second, shorter wave.
  static const lean = (k: 46.0, c: 5.4), wave = (k: 120.0, c: 9.0);
}

/// Thick ink in the bars. Lengths are in points, time in seconds.
abstract final class Tubes {
  /// The waiting bar: how full it is; there and back; how strongly it is tilted to each side, and by
  /// the phone. That is much weaker than [push]: the ink has to leave the lower end each time, or
  /// it looks like progress.
  static const double fill = .42, period = 3.4, push = 3.6, lean = 1.2;

  /// Friction of the ink; how much harder a thin film flows, which makes the tail; how much
  /// neighbours pull each other along, so there are no ripples.
  static const double drag = 3.5, film = .09, smooth = 2500;

  /// The ink is a film under this share of the height and touches the top from the second one.
  static const double lumpFrom = .26, lumpFull = 1.1;

  /// The portion of new ink in a bar that fills: how high and how wide it swells, its speed.
  static const double swell = 3, swellWidth = 16, pace = 420;

  /// It starts so far before the tube, moves the edge so far before it and ends so far past it.
  static const double portionFrom = 20, portionReach = 14, portionPast = 24;

  /// How far the edge stretches: a share of its speed, at most a share of the height.
  static const double reach = .1, stretch = .5;

  /// While the next parts are on their way they are that pale, and the edge reaches for them once
  /// in [pull] seconds.
  static const double pale = .38, pull = 2.2;
}

/// The ink in the tube of a lesson. Shares of the height, but for what is in points.
abstract final class Trails {
  /// How deep the ink is while words are left; the empty glass at the right end then, and how far
  /// the round edge stays from the end.
  static const double deep = .74, gap = .5, edgeGap = .14;

  /// The least length of the ink, and of the lighter one after the learned words.
  static const double least = .9, leastRest = .6;

  /// How round the edge is; the line between the two inks at its thickest.
  static const double bulge = .6, border = .055;

  /// The bubbles in a full tube with their springs, how far one is from the other, and their rim.
  static const bubbles = [
    (radius: .22, y: .38, k: 15.0, c: 5.2),
    (radius: .12, y: .3, k: 8.0, c: 3.6),
  ];
  static const double apart = .42, rim = .05;

  /// The phone is tilted: how much deeper the ink gets at the lower end, how far its edge leans when
  /// it runs forward and back, and the share of that for the edge between the two inks.
  static const double rise = .18, ahead = 1.5, back = .35, inner = .45;

  /// The shorter wave is that share of the speed of the first one; the strongest lean; the
  /// surface of ink shorter than [leanFor] leans less.
  static const double waveBy = .03, leanMost = 1.12, leanFor = 3;

  /// The surface and the round edge never get closer than that to the glass, or lower than that.
  static const double brim = .985, bed = .2;

  /// The tilt at which the bubbles come to the end of the tube.
  static const double far = .5;

  /// The ink rests when it is so close to its place, and moves again when the tilt has changed by
  /// [wake].
  static const double calm = .001, wake = .01;

  /// The light: its place, how far it is under the surface, its thickness, the length of the ink
  /// that has it, and its own length in points.
  static const double glossFrom = .525, glossDepth = .2, glossWidth = .13;
  static const double glossFor = 2.4, glossLength = 26;
}

/// The drop that runs round a ring while the app waits.
abstract final class Rings {
  /// One turn in seconds; how much quicker the drop is on the way down than on the way up.
  static const double turn = 1.15, fall = .5;

  /// Half of the thickness of the drop in shares of the line. A quick one is thinner by [thin].
  static const double head = 1.28, tail = .3, thin = .14;

  /// How long the drop is, in radians, and how much longer when it is quick.
  static const double length = 2.9, stretch = .9;

  /// The ring under the drop.
  static const double pale = .24;
}

/// The drop that runs between two places: tabs, the menu, the knob of a switch.
abstract final class Drops {
  /// How much thinner the tail of a stretched drop is and how quickly it narrows; how much higher
  /// a squeezed drop is.
  static const double neck = .55, taper = 1.3, swell = .4;

  /// How soon the tail changes sides when the drop turns back, in seconds.
  static const double turn = .06;

  /// The ink in a switch: how far it is ahead of the knob, in points, and how much more when it is
  /// on; the share of the way where it has caught up with the knob, which changes color there.
  static const double ahead = 3, aheadOn = 6, wet = .2;
}

/// The ink at the upper edge of a panel that comes from below.
abstract final class Brims {
  /// The part of the way where the panel brakes hard enough to throw the ink up, the most of that
  /// braking, in points per second², and how far the ink goes for each point of it.
  static const double from = .12, hardest = 9000, share = .004;

  /// The highest it gets, in points, and the share of that for the handle on the edge.
  static const double most = 6, handle = .6;
}

/// How the blots flow when the phone is tilted. Gravity is measured in shares of g, time in seconds.
abstract final class Tilt {
  /// How often the sensor is read. Smoothing takes the tremor of hands out.
  static const sample = Duration(microseconds: 16667);
  static const double smooth = .12;

  /// A smaller change is ignored; how soon the pull comes near to its limit.
  static const double dead = .015, full = .25;

  /// The phone that has not moved more than that for [rest] is held in a new way, which becomes the
  /// zero in about [settle]. While it moves, the zero follows in about [drift].
  static const double move = .05, rest = 5, settle = 3, drift = 30;

  /// The share of the movement on questions and answers.
  static const double ask = .4;

  /// The farthest shift of a blot in points and its spring.
  static const blot = (way: 5.0, k: 60.0, c: 13.0);
  static const pink = (way: 7.0, k: 110.0, c: 15.0);
  static const amber = (way: 3.0, k: 35.0, c: 11.0);

  /// The outline and the drops go further than the body, in 1/120 of its width; the pupils, in
  /// radii of the eye, go first.
  static const double sag = 1.8, drops = 3, gaze = .24;
  static const eyes = (k: 160.0, c: 20.0);

  /// How far a tilted blot stays from texts, buttons and the edge, in points.
  static const double margin = 2;
}

abstract final class Motion {
  /// How far the outline of a resting blot sways, and how often it is redrawn.
  static const idleSway = .75, idleFrame = Duration(milliseconds: 33);

  /// The app waits with reduced motion: from bright to dim, and how dim the ink of a bar and of a
  /// ring gets.
  static const breathe = Duration(milliseconds: 800);
  static const double dimBar = .62, dimRing = .35;

  /// A file that opens sooner is shown at once, without a screen of waiting.
  static const openFile = Duration(milliseconds: 400);

  /// The eyes of the file look around while it opens. A page that is not ready fades to
  /// [blankDim] and back.
  static const look = Duration(milliseconds: 2400);
  static const blank = Duration(milliseconds: 1400);
  static const double blankDim = .35;

  /// A marked page takes its place among the four, or there is no room for it.
  static const place = Duration(milliseconds: 320);
  static const shake = Duration(milliseconds: 320);

  /// The ring around a page found by its number, and the share of the time it stays whole.
  static const foundPage = Duration(milliseconds: 1500);
  static const double foundHold = .35;

  /// A tap that comes so soon after a button has changed was meant for the one before it.
  static const secondTap = Duration(milliseconds: 300);

  /// How long it is written at a button why its word is not heard.
  static const reason = Duration(seconds: 4);

  /// A panel comes from below and leaves.
  static const panel = Duration(milliseconds: 300);

  /// The page moves by itself to what the user has just opened, as fast as a panel.
  static const scroll = Duration(milliseconds: 300);

  /// The page follows the voice to the next line of a dialogue.
  static const toLine = Duration(milliseconds: 500);

  /// With reduced motion a new pose fades in over the old one.
  static const poseFade = Duration(milliseconds: 200);

  /// A blot that was not drawn for so long is met in its final look.
  static const unseen = Duration(milliseconds: 250);

  /// The number of the day comes after the blot has left its place; how small it is at first.
  static const number = Duration(milliseconds: 260);
  static const double numberFrom = .8;

  /// An answer or a new question: the whole movement, which is also the wave of the panel.
  static const scene = Duration(milliseconds: 1100);

  /// Its parts. The panel rises and leaves; the card and the answer options come.
  static const rise = Duration(milliseconds: 420);
  static const leave = Duration(milliseconds: 320);
  static const card = Duration(milliseconds: 300);

  /// After more cards are taken the lessons go to their new place, and the line under the button
  /// waits and comes, each as long as [comes].
  static const lessons = Duration(milliseconds: 420);
  static const comes = Duration(milliseconds: 250);

  /// The ink over the translation of a sentence shakes from a touch. After the answer it waits until
  /// it is known where the page will stand, but not longer than [drinkWait]. Then its drops fly to
  /// the blot, each for [drink] and [drinkNext] after the one before.
  static const flinch = Duration(milliseconds: 420);
  static const drinkWait = Duration(milliseconds: 100);
  static const drink = Duration(milliseconds: 500);
  static const drinkNext = Duration(milliseconds: 40);

  /// The missing word of a sentence comes in the place of its ink.
  static const found = Duration(milliseconds: 420);
  static const options = Duration(milliseconds: 360);

  /// A word goes down under a finger and up again. If it is already down, it comes up for [keyAgain].
  static const key = Duration(milliseconds: 80);
  static const keyAgain = Duration(milliseconds: 90);

  /// The label of a question fades before the top bar cuts it. "More" comes and goes.
  static const cue = Duration(milliseconds: 200);

  /// The tick or the cross of an answer or the check mark of a choice is drawn.
  static const stroke = Duration(milliseconds: 340);
  static const ease = Cubic(.16, 1, .3, 1), leaveEase = Cubic(.5, 0, .8, .5);

  /// A word has grown: the drop waits at the blot and jumps to the mark of the level, to the side of
  /// the answer options. Any other new level only waits.
  static const hopWait = Duration(milliseconds: 220);
  static const hop = Duration(milliseconds: 420);
  static const levelWait = Duration(milliseconds: 300);
  static const hopEase = Cubic(.35, 0, .6, 1), hopArc = Offset(52, -24);

  /// The drop of a voice whose recording is being prepared jumps, squashes, rests: one round, the
  /// share of it for each of the three moves, how high, and its width and height on the way.
  static const talk = Duration(milliseconds: 1200);
  static const double talkMove = .2, talkHop = 5;
  static const talkUp = Size(.94, 1.08), talkDown = Size(1.08, .92);

  /// The line of a dialogue that sounds: its outline changes, its drop grows and gets a face. The
  /// mouth opens or closes, and is never less open than that.
  static const talkEdge = Duration(milliseconds: 200);
  static const talkGrow = Duration(milliseconds: 300);
  static const talkFace = Duration(milliseconds: 200);
  static const mouth = Duration(milliseconds: 440);
  static const double mouthLeast = .35;

  /// Where they come from.
  static const riseFrom = Offset(0, 56);
  static const cardFrom = Offset(18, 0), optionsFrom = Offset(0, 22);
  static const comeOpacity = .2;
}

/// Spacing between things. Screen margins are [s16].
abstract final class Space {
  static const double s4 = 4, s8 = 8, s12 = 12, s16 = 16, s20 = 20, s24 = 24;
  static const double s32 = 32;
}

abstract final class Sizes {
  static const double touch = 44,
      touchAndroid = 48,
      button = 58,
      quietButton = 48,
      input = 50;
  static const double row = 56, card = 62, navBar = 44, menu = 56, alert = 310;

  /// Frame of a crop and the dot on its corner; a photo tile is 3 by 4.
  static const double cropFrame = 3, cropDot = 20, photoTile = 3 / 4;

  /// The mark on a page of a file, how far it goes over the corner, its outline and the room
  /// around it. The frame of a marked page and the gap under it.
  static const double check = 32, checkOver = 6, checkLine = 2.5, checkGap = 3;
  static const double pageFrame = 4, pageGap = 2;

  /// The ring around a page found by its number; with reduced motion it is a [pageFrame].
  static const double foundRing = 7;

  /// The only page of a file, as a share of the width.
  static const double onePage = .72;

  /// The places for four pages: beside the words and under them.
  static const place = Size(44, 52), placeLow = Size(66, 44);

  /// On a narrower screen the places are under the words.
  static const double narrow = 360;

  /// The file with a face, usual and with large text.
  static const file = Size(128, 136), fileSmall = Size(76, 81);

  /// Width of a small photo and height of the bar that runs while the AI is working.
  static const double thumb = 78, waitBar = 20;

  /// The Today blot at the start of the day: points and share of the screen width.
  static const double blot = 286, blotShare = .73;

  /// Room for the Today blot at any size, so that the button below stays in place. The small
  /// blots around it: points and share of the screen width.
  static const double pool = 318, pink = 92, pinkShare = .22;

  /// Above the blot of a finished day, which has no such room.
  static const double poolTop = 28;
  static const double amber = 76, amberShare = .18;

  /// The blots of an empty screen; the one that asks; the one that answers.
  static const double emptyBlot = 170, emptyPink = 64;
  static const double downloadBlot = 52;

  /// The picture of a text in the block that offers to create texts.
  static const offerPicture = Size(92, 49);

  /// The picture of a kind of a text.
  static const kindPicture = Size(96, 56);
  static const double numberDrop = 32;
  static const double askBlot = 92, askBlotSmall = 64, answerBlot = 112;

  /// A question with a sentence: its blot, from the blot to the card, over the text of the card,
  /// and the line under the word.
  static const double sentenceBlot = 72, sentenceBlotSmall = 52;
  static const double sentenceGap = 6, sentenceTop = 14, underline = 3;

  /// The ink in the place of a missing word: its width, how high it stands over the line of the text
  /// and how far it goes below it, and the room on both sides. Shares of the text size: the length
  /// of the word is a secret.
  static const double missing = 3.5, missingOver = 1.06, missingUnder = .36;
  static const double missingSide = .1;

  /// A word that can be pressed: how far its key goes over the letters, the room to the next word,
  /// the outline and the lower edge.
  static const double keySide = 4, keyOver = 1, keyGap = 2;
  static const double keyLine = 1.5, keyEdge = 3;

  /// An answer option: in two columns, in one, and with a long text. A typed answer.
  static const double option = 100, optionLow = 84, optionLong = 60;
  static const double typed = 64;

  /// With the options in one column: under the text of an option, the button that plays the word,
  /// and the wave of the panel when there is no more room for it.
  static const double optionUnder = 10, playButtonLow = 60, waveLow = 8;

  /// There too: the blot that answers, with and without more room, and how deep it is in the panel.
  static const double columnBlot = 80, columnBlotLow = 72, columnBlotDip = 60;

  /// The blot behind the button, when the options leave it no room.
  static const double hiddenBlot = 50;

  /// How high the text of an answer fades over the button when it goes on below, at most and at
  /// least.
  static const double fade = 36, fadeLow = 8;

  /// The largest text of the tag on the border of an option.
  static const double tagText = 28;

  /// The narrowest option in two columns at the usual text size.
  static const double optionWidth = 137;
  static const double bubble = 106, playButton = 74, progress = 12, wave = 26;

  /// The ring around a speaker while the voice is loading, in a small and in the large button.
  static const double ring = 36, ringLarge = 44, ringLine = 3;

  /// The line around a button that the keyboard is on, and from it to the shape of the button. In a
  /// row: how far it goes out on the sides, and how far it stays in from the ends.
  static const double focus = 3, focusGap = 3, focusRow = 8, focusRowEnds = 2;

  /// The ring without anything inside: beside a text and over the whole screen.
  static const double ringSmall = 20, ringLineSmall = 2.5, ringPage = 28;

  /// Why a word is not heard: how far the bubble goes over its button or over the card of a
  /// question and how much of the screen it takes; its square tail, half of which is seen.
  static const double reasonOver = 4,
      reasonOverCard = 18,
      reasonShare = .52,
      reasonTail = 10;

  /// The mark of the level of a word: in a list, small, on the word. It grows with the text up to
  /// [levelGrow] times. The tube of a lesson: in the list and in the lesson.
  static const double level = 30, levelSmall = 26, levelLarge = 64;
  static const double levelGrow = 1.5, trail = 22, trailLarge = 30;

  /// The dot of the ink before a number under the tube: a share of the text, at most in points,
  /// and the space after it.
  static const double inkDot = .72, inkDotMax = 16, inkDotGap = .35;

  /// The blot of a lesson whose words are all learned.
  static const double learnedBlot = 72;

  /// The new level after an answer: the plate, also in the title, and its largest text, from the
  /// right edge of the card, the line that it gets over "Next". The drop that jumps to it.
  static const double levelTag = 24, levelTagInTitle = 28, levelText = 20;
  static const double levelSide = 14;
  static const double levelLine = 28, hop = 14;

  /// How much a small mark in a row covers the next one.
  static const double levelOver = 7;

  /// The drop of the voice that reads a text: at the usual text size and at most.
  static const double voiceDrop = 21, voiceDropMax = 28;

  /// Between the two drops of a dialogue.
  static const double voiceDropGap = 3;

  /// A bubble of a dialogue: its least width as a share of the page, its outline. On a screen that
  /// is narrower than so many lines of body text are high it takes the whole width.
  static const double talkShare = .6, talkEdge = 1.5, talkNarrow = 17;

  /// The drop before the name, at the usual text size, and how much lower than the name it starts,
  /// as a share of the text size.
  static const double talkDrop = 15.75, talkDropTop = .16;

  /// The line that sounds: its outline, how much bigger its drop is, and how much of that is below.
  static const double talkNowEdge = 3, talkDropGrowth = 9, talkDropSink = 3;

  /// How much of that line has to be seen for the page to follow the voice. Where the page brings
  /// it: a share of the free height from the top.
  static const double lineSeen = 24, lineRest = .2;

  /// The button back to that line: its arrow, its largest text and the same on a [narrow] screen,
  /// how far below its place it starts, and how high the soft edge goes over it.
  static const double lineArrow = 24, lineText = 22, lineTextSmall = 20;
  static const double lineButtonRise = 12, lineButtonFade = 28;

  /// The highest bottom buttons with a card over them, as a share of the screen.
  static const double footerShare = .45;

  /// The drop under an icon of the menu.
  static const tabSpot = Size(49, 29);

  /// A switch and its knob in both states.
  static const toggle = Size(51, 31);
  static const double knobOff = 20, knobOn = 27;

  /// Soft edge and blur of the translucent panels.
  static const double softEdge = 12, blur = 10;

  /// How far a page scrolls until the panel over its top is there in full.
  static const double topFade = 12;
}

abstract final class Radii {
  static const double study = 26, work = 16, mark = 6, page = 4;

  /// Hand-cut corners: about the same radius, never twice the same corner.
  static const blobby = BorderRadius.only(
    topLeft: Radius.elliptical(30, 28),
    topRight: Radius.elliptical(26, 32),
    bottomRight: Radius.elliptical(32, 26),
    bottomLeft: Radius.elliptical(24, 30),
  );
  static const blobbyCard = BorderRadius.only(
    topLeft: Radius.elliptical(28, 24),
    topRight: Radius.elliptical(24, 30),
    bottomRight: Radius.elliptical(30, 22),
    bottomLeft: Radius.elliptical(22, 28),
  );

  /// Answer options take turns.
  static const options = [
    BorderRadius.only(
      topLeft: Radius.elliptical(34, 30),
      topRight: Radius.elliptical(28, 36),
      bottomRight: Radius.elliptical(36, 28),
      bottomLeft: Radius.elliptical(26, 34),
    ),
    BorderRadius.only(
      topLeft: Radius.elliptical(28, 36),
      topRight: Radius.elliptical(36, 28),
      bottomRight: Radius.elliptical(26, 34),
      bottomLeft: Radius.elliptical(34, 30),
    ),
  ];

  /// The tag on the border of an option.
  static const tag = BorderRadius.only(
    topLeft: Radius.elliptical(12, 11),
    topRight: Radius.elliptical(10, 13),
    bottomRight: Radius.elliptical(13, 10),
    bottomLeft: Radius.elliptical(9, 12),
  );

  /// The bubble of a question. The sharp corner points at the blot that asks.
  static const bubble = BorderRadius.only(
    topLeft: Radius.elliptical(34, 32),
    topRight: Radius.elliptical(30, 36),
    bottomRight: Radius.elliptical(36, 30),
    bottomLeft: Radius.elliptical(12, 12),
  );
  static const sentence = BorderRadius.only(
    topLeft: Radius.elliptical(26, 30),
    topRight: Radius.elliptical(32, 28),
    bottomRight: Radius.elliptical(30, 34),
    bottomLeft: Radius.elliptical(34, 28),
  );

  /// A word that can be pressed.
  static const key = BorderRadius.only(
    topLeft: Radius.elliptical(8, 7),
    topRight: Radius.elliptical(7, 9),
    bottomRight: Radius.elliptical(9, 7),
    bottomLeft: Radius.elliptical(7, 8),
  );

  /// The mark on a page of a file.
  static const check = BorderRadius.only(
    topLeft: Radius.elliptical(17, 15),
    topRight: Radius.elliptical(14, 18),
    bottomRight: Radius.elliptical(18, 13),
    bottomLeft: Radius.elliptical(13, 16),
  );

  /// The places for pages take turns.
  static const places = [
    BorderRadius.only(
      topLeft: Radius.circular(11),
      topRight: Radius.circular(9),
      bottomRight: Radius.circular(12),
      bottomLeft: Radius.circular(8),
    ),
    BorderRadius.only(
      topLeft: Radius.circular(9),
      topRight: Radius.circular(12),
      bottomRight: Radius.circular(8),
      bottomLeft: Radius.circular(11),
    ),
  ];

  /// The button back to the line of a dialogue that sounds.
  static const lineButton = BorderRadius.only(
    topLeft: Radius.circular(22),
    topRight: Radius.circular(26),
    bottomRight: Radius.circular(21),
    bottomLeft: Radius.circular(24),
  );

  /// The bubbles of a dialogue. The sharp corner is at the side of the person.
  static const talk1 = BorderRadiusDirectional.only(
    topStart: Radius.elliptical(8, 8),
    topEnd: Radius.elliptical(26, 24),
    bottomEnd: Radius.elliptical(24, 28),
    bottomStart: Radius.elliptical(22, 24),
  );
  static const talk2 = BorderRadiusDirectional.only(
    topStart: Radius.elliptical(24, 26),
    topEnd: Radius.elliptical(8, 8),
    bottomEnd: Radius.elliptical(22, 24),
    bottomStart: Radius.elliptical(26, 22),
  );
  static const bubbleBelow = BorderRadius.only(
    topLeft: Radius.elliptical(12, 12),
    topRight: Radius.elliptical(34, 34),
    bottomRight: Radius.elliptical(30, 30),
    bottomLeft: Radius.elliptical(36, 36),
  );
}

/// Text styles without a color: text takes [AppColors.ink] unless told otherwise.
/// Words, translations and answers never use Shantell Sans: its Cyrillic letters
/// can be mistaken for Latin ones.
abstract final class AppText {
  static const _w800 = [FontVariation('wght', 800)];
  static const _w700 = [FontVariation('wght', 700)];
  static const _shantell = 'ShantellSans';

  /// Text that gets smaller to keep its words whole stops here.
  static const double minSize = 11;

  /// A word of the user in a list gets smaller to stay whole, but not below this part of its size.
  static const double minWordScale = .6;

  static const num = TextStyle(
    fontFamily: _shantell,
    fontVariations: _w800,
    fontWeight: FontWeight.w800,
    fontSize: 92,
    height: .95,
  );

  /// The number under the Today blot.
  static const numOutside = TextStyle(
    fontFamily: _shantell,
    fontVariations: _w800,
    fontWeight: FontWeight.w800,
    fontSize: 61,
    height: .95,
  );
  static const largeTitle = TextStyle(
    fontFamily: _shantell,
    fontVariations: _w800,
    fontWeight: FontWeight.w800,
    fontSize: 30,
    height: 1.15,
  );
  static const title = TextStyle(
    fontFamily: _shantell,
    fontVariations: _w800,
    fontWeight: FontWeight.w800,
    fontSize: 23,
    height: 1.22,
  );
  static const button = TextStyle(
    fontFamily: _shantell,
    fontVariations: _w800,
    fontWeight: FontWeight.w800,
    fontSize: 20,
    height: 1.2,
  );
  static const buttonSmall = TextStyle(
    fontFamily: _shantell,
    fontVariations: _w800,
    fontWeight: FontWeight.w800,
    fontSize: 17,
    height: 1.2,
  );
  static const card = TextStyle(
    fontFamily: _shantell,
    fontVariations: _w700,
    fontWeight: FontWeight.w700,
    fontSize: 19,
    height: 1.22,
  );
  static const wordXl = TextStyle(
    fontSize: 29,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  static const wordL = TextStyle(
    fontSize: 24,
    fontWeight: FontWeight.w700,
    height: 1.2,
  );
  static const wordM = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w700,
    height: 1.28,
  );
  static const sentence = TextStyle(
    fontSize: 20.4,
    fontWeight: FontWeight.w500,
    height: 1.45,
  );
  static const answer = TextStyle(
    fontSize: 19,
    fontWeight: FontWeight.w600,
    height: 1.25,
  );
  static const headline = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w600,
    height: 1.3,
  );
  static const body = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w400,
    height: 1.38,
  );
  static const sub = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w400,
    height: 1.36,
  );
  static const foot = TextStyle(
    fontSize: 13.5,
    fontWeight: FontWeight.w400,
    height: 1.4,
  );

  /// Language code before a translation.
  static const code = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w600,
    height: 1.4,
  );
  static const tab = TextStyle(
    fontSize: 11.5,
    fontWeight: FontWeight.w600,
    height: 1.15,
  );
  static const dropNumber = TextStyle(
    fontFamily: _shantell,
    fontVariations: _w800,
    fontWeight: FontWeight.w800,
    fontSize: 16,
    height: 1,
  );
  static const reading = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w400,
    height: 1.62,
  );

  /// A line of a dialogue, its translation and the name of who says it.
  static const reply = TextStyle(
    fontSize: 20,
    fontWeight: FontWeight.w400,
    height: 1.5,
  );
  static const replyTranslation = TextStyle(
    fontSize: 16.15,
    fontWeight: FontWeight.w400,
    height: 1.36,
  );
  static const speaker = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w600,
    height: 1.36,
  );

  /// Style of a word that a question or an answer is about: a long one is smaller.
  /// In a [isLow] question it leaves more room for the answer.
  static TextStyle word(String text, {bool isLow = false}) =>
      switch (text.characters.length) {
        > 45 => wordM,
        > 24 when isLow => wordM,
        > 14 => wordL,
        _ => wordXl,
      };

  /// The same next to the blot, over a sentence.
  static TextStyle wordOver(String text) => switch (text.characters.length) {
    > 45 => headline,
    > 14 => wordM,
    _ => wordL,
  };
}

/// Limits the growth of screen titles and button labels, so that long words are
/// not split in the middle: 1.7 times on a 393 pt wide screen, less on narrower.
class DisplayTextScale extends StatelessWidget {
  const DisplayTextScale({super.key, required this.child});

  static const double max = 1.7;

  /// Above this a page with pictures gives the text its own line.
  static const double large = 1.2;

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.withClampedTextScaling(
    maxScaleFactor: max * min(1, MediaQuery.widthOf(context) / 393),
    child: child,
  );
}

/// The same tokens for stock Cupertino parts: pickers, dialogs, text selection.
CupertinoThemeData cupertinoTheme(AppColors c) => CupertinoThemeData(
  brightness: c.brightness,
  primaryColor: c.link,
  primaryContrastingColor: c.onLink,
  scaffoldBackgroundColor: c.bg,
  barBackgroundColor: c.sheet,
  textTheme: CupertinoTextThemeData(
    primaryColor: c.link,
    textStyle: const CupertinoThemeData().textTheme.textStyle
        .merge(AppText.body)
        .copyWith(color: c.ink, letterSpacing: 0),
  ),
);
