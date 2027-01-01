# Bayna Yadak MP3
The course uses the existing `audio/index.js` and generated `audio/bayna-index.js`. The existing recordings are not modified.
To generate the missing clips locally, with internet access:
```sh
python -m pip install edge-tts==7.4.3
python scripts/build_bayna_audio.py
```
Review the MP3 pronunciation and commit only `audio/bayna/` and `audio/bayna-index.js` when ready. No automation writes to GitHub. The app uses device Arabic TTS when an MP3 is absent. The updated audio manifest is network-first in the service worker.
