import 'beat.dart';
import 'enums.dart';
import 'track.dart';

/// Master bar containing global measure settings (time signature, tempo, repeats).
class MasterBar {
  Score? score;
  int index;
  int timeSignatureNumerator;
  int timeSignatureDenominator;
  bool isRepeatStart;
  int repeatCount;
  int alternateEndings;
  String? marker;
  int markerColor;
  int keySignature;
  int keySignatureType;
  TripletFeel tripletFeel;
  bool isDoubleBar;
  final List<Automation> tempoAutomations;

  MasterBar({
    this.score,
    this.index = 0,
    this.timeSignatureNumerator = 4,
    this.timeSignatureDenominator = 4,
    this.isRepeatStart = false,
    this.repeatCount = 0,
    this.alternateEndings = 0,
    this.marker,
    this.markerColor = 0xFF000000,
    this.keySignature = 0,
    this.keySignatureType = 0,
    this.tripletFeel = TripletFeel.none,
    this.isDoubleBar = false,
    List<Automation>? tempoAutomations,
  }) : tempoAutomations = tempoAutomations ?? [];

  MasterBar? get previousMasterBar {
    if (score != null && index > 0 && index - 1 < score!.masterBars.length) {
      return score!.masterBars[index - 1];
    }
    return null;
  }
}

/// The root model holding song metadata, master bars, and instrument tracks.
class Score {
  String title;
  String subTitle;
  String artist;
  String album;
  String words;
  String music;
  String copyright;
  String tab;
  String instructions;
  String notices;
  int tempo;
  String tempoLabel;
  final List<MasterBar> masterBars;
  final List<Track> tracks;

  Score({
    this.title = '',
    this.subTitle = '',
    this.artist = '',
    this.album = '',
    this.words = '',
    this.music = '',
    this.copyright = '',
    this.tab = '',
    this.instructions = '',
    this.notices = '',
    this.tempo = 120,
    this.tempoLabel = '',
    List<MasterBar>? masterBars,
    List<Track>? tracks,
  })  : masterBars = masterBars ?? [],
        tracks = tracks ?? [];

  void addMasterBar(MasterBar masterBar) {
    masterBar.score = this;
    masterBar.index = masterBars.length;
    masterBars.add(masterBar);
  }

  void addTrack(Track track) {
    track.score = this;
    track.index = tracks.length;
    tracks.add(track);
  }
}
