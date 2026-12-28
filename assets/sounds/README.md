# Sounds of the launch, of answers and of the end of a session

Two sets with the same nine files: `drops` (a thick drop of ink, the default) and `notes` (a soft mallet on wooden bars).
WAV, 44.1 kHz, 16 bit, mono. When each file plays is in `lib/speech/sounds.dart`.

## Origin and licence

Every file is computed by `tool/make_sounds.py` from sine waves and noise for this project. There are no samples, recordings
or third-party sounds in them. The script and the files are under the licence of this repository, AGPL-3.0.

To make them again: `python3 tool/make_sounds.py`. The result is the same on every run.
