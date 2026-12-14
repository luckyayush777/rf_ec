# Asset credits

`assets/sounds/card_swipe.wav` is the unmodified [Card swipe WAV from Slap Alert](https://slapalert.com/sounds/card-swipe), released under [CC0 1.0](https://creativecommons.org/publicdomain/zero/1.0/).

`assets/manual-screwdriver.wav` is the repository's mono, 22.05 kHz adaptation of **“Screwdriver, Ratchet, A” by InspectorJ**, licensed under **Creative Commons Attribution 4.0**.

- Original recording: https://freesound.org/s/393492/
- License: https://creativecommons.org/licenses/by/4.0/

Keep this attribution with distributed builds. GPU and testing-desk assets are copied from this repository's Blender workflow; their editable sources and authoring notes remain under `../models/`.

`assets/cleaning-complete.ogg` is **Win Jingle by Fupi**, licensed CC0. It remains a retained reference asset; the current Godot cleaning cue uses the supplied `clean_jingle.wav` below.

- Source: https://opengameart.org/content/win-jingle

`assets/sounds/compressed_air.wav` and `assets/sounds/clean_jingle.wav` were supplied for this Godot port. The former plays during the Dev blower hold; the latter plays when each part becomes clean.

`assets/sounds/gpu_sounds/gpu_attach_short.wav` and `assets/button_press.ogg` were supplied for the testing station. They play when the GPU seats in the test board and when the monitor is turned on.

`assets/sounds/gpu_sounds/sticker_peel_gpu_use.wav` was supplied for the fan-bearing service and plays while the hub sticker peels. The fan's dry-bearing grind is synthesized in code until a recording is supplied. The air blower's motor is likewise synthesized in `scripts/gpu_cleaning.gd` until `assets/sounds/air_blower.wav` is supplied, and its dust-cloud texture and the dust noise are generated at runtime. The racing test game's sound is synthesized live in `scripts/test_monitor.gd`.

`assets/sounds/ambient_gpu.wav` and `assets/sounds/loud_gpu.wav` were supplied for GPU fan audio. The testing station loops their sustained middle sections and blends them according to remaining dust.

`assets/sounds/pc/keypress-001.wav` to `keypress-012.wav` are single keystrokes from **Keyboard Soundpack #1 [Typing and Single Keystrokes] by unicaegames** (Cherry KC 1000), licensed CC0. They play when sitting down at the shop computer, on its F1-F3 page keys and when stepping away.

- Source: https://opengameart.org/content/keyboard-soundpack-1-typing-and-single-keystrokes

`assets/sounds/pc/mouse_click.wav` and `assets/sounds/pc/mouse_release.wav` are `mouseclick1.wav` and `mouserelease1.wav` from **UI Audio by Kenney** (kenney.nl), licensed CC0. They play on mouse presses and releases at the shop computer.

- Source: https://kenney.nl/assets/ui-audio (via https://github.com/Calinou/kenney-ui-audio)

`assets/sounds/gpu_sounds/spudger_scraping.mp3` and `assets/sounds/gpu_sounds/ipa_wipe.mp3` (a window being wiped) were supplied for the paste tools. `assets/sounds/spudger_scrape.wav` and `assets/sounds/ipa_wipe.wav` are the in-game loops made from them: high-passed (150 Hz and 100 Hz) to remove rumble, the scrape compressed, band-limited to 650 Hz-11.5 kHz and spectrally filtered to suppress sustained tones and background noise, the wipe's long silences shortened, each end crossfaded into its start, and the wipe set 6 dB below the scrape. They loop while the spudger or IPA wipe is on a paste face; the IPA wipe loop also plays while wiping the fan shaft.

The four sounds below were cut from Freesound previews, mixed to mono 44.1 kHz, high-passed to remove rumble and peak-normalised. Keep the CC-BY attributions with distributed builds.

- `assets/sounds/paste_squeeze.wav` loops while the paste syringe squeezes. It joins the five clean squeeze strokes (gaps removed, each end crossfaded into its start) from **"Toothpaste manipulation" by MaslovyTygr**, licensed **Creative Commons Attribution 4.0**. Source: https://freesound.org/s/736059/
- `assets/sounds/oil_drop.wav` plays once per fan-oiler drop, slightly re-pitched each time. It is **"Oil Squirts.wav" by Augdog** (oil squirted from a dropper), licensed **Creative Commons Attribution 4.0**. Source: https://freesound.org/s/210214/
- `assets/sounds/gpu_unbox.wav` plays as the delivery box opens: the first flap-opening pass of **"box cardboard open part flaps.wav" by kyles** (CC0, https://freesound.org/s/452567/), then, as the card lifts out, a second of plastic crinkle 7 dB lower from **"Opening Plastic Package" by rodrigocswm** (CC0, https://freesound.org/s/434674/).
- `assets/sounds/gpu_set_down.wav` plays when the card lands in its holder or on the bench, and when a detached assembly is placed on the table. It is the main impact of **"Plastic object being set down" by bwarpus99**, licensed CC0. Source: https://freesound.org/s/452535/

License: https://creativecommons.org/licenses/by/4.0/

The two megacorp-glue tool loops were cut from Freesound previews, both licensed **CC0 1.0** (https://creativecommons.org/publicdomain/zero/1.0/): decoded to mono 44.1 kHz, second-order high-pass, an equal-power crossfade from each loop's end into its start, peak-normalised and stored as 16-bit PCM WAV.

- `assets/sounds/heat_gun.wav` loops while the heat gun's trigger is held, re-pitched as its motor winds up and coasts down. It is the steady blowing of **"Hair Dryer / Hairdryer" by Breviceps** (a heat gun is a hotter hair dryer): 4.0-18.0 s, 90 Hz high-pass and 9 kHz low-pass, 0.5 s crossfade, -3 dBFS peak, 13.5 s. Source: https://freesound.org/s/457028/
- `assets/sounds/suction_pen.wav` loops while the suction pen is held, louder while it sucks up soft glue. It is **"Dental tube sucking in mouthwash, suction pipe.wav" by mht23SD**: 0.6-4.6 s, 120 Hz high-pass, 0.3 s crossfade, -2 dBFS peak, 3.7 s. Source: https://freesound.org/s/707322/

The two payment one-shots were cut from Freesound previews, both licensed **CC0 1.0** (https://creativecommons.org/publicdomain/zero/1.0/): decoded to mono 44.1 kHz, high-passed, a 5 ms fade-in and a squared fade-out, peak-normalised and stored as 16-bit PCM WAV.

- `assets/sounds/payment_kaching.wav` plays whenever a returned card is paid for. It is the first 1.8 s of **"Cash Register Purchase" by Zott820** (60 Hz high-pass, 0.6 s fade-out, -2 dBFS peak). Source: https://freesound.org/s/209578/
- `assets/sounds/payment_tip.wav` follows the ka-ching 0.45 s later when a customer tips. It is the first 2.4 s of **"Success Jingle" by Kastenfrosch** (80 Hz high-pass, 0.5 s fade-out, -4 dBFS peak). Source: https://freesound.org/s/521949/

The two reassembly one-shots were cut from Freesound previews, both licensed **CC0 1.0** (https://creativecommons.org/publicdomain/zero/1.0/): decoded to mono 44.1 kHz, second-order 120 Hz high-pass, a 2 ms fade-in and a squared fade-out, peak-normalised to -2 dBFS and stored as 16-bit PCM WAV.

- `assets/sounds/part_snap.wav` plays when the heatsink or fan goes back on with its work done (a part refitted unfinished gets the set-down thud instead). It is the click of **"Lego Click (short)" by ImmergoMedia** (two Lego pieces tapped together, 0.022-0.110 s), followed 55 ms later by the same click at 0.85x pitch and 0.55 gain for a stud-snap "click-clack", 0.16 s. Source: https://freesound.org/s/670000/
- `assets/sounds/fan_cable_click.wav` plays as the fan cable's plug clicks home, and at 0.8x pitch as it is unplugged. It is the second plug-in click of **"USB plug in, short, two sticks, mono" by mm.802** (0.322-0.388 s), 0.07 s. Source: https://freesound.org/s/737898/

The two spray gun control one-shots were cut from Freesound previews, both licensed **CC0 1.0** (https://creativecommons.org/publicdomain/zero/1.0/): decoded to mono 44.1 kHz, second-order high-pass, a 3 ms fade-in and a squared fade-out, peak-normalised to -2 dBFS and stored as 16-bit PCM WAV. Each plays slightly re-pitched on the `SprayGunControls` mixer channel.

- `assets/sounds/spray_gun_colour.wav` plays when the gun's cup loads the next colour. It is one shake of **"Spray Can Rattle 170428_1483.wav" by megashroom** (a nearly empty spray paint can, its mixing ball rattling): 2.755-3.300 s, 150 Hz high-pass, 0.15 s fade-out, 0.55 s. Source: https://freesound.org/s/390334/
- `assets/sounds/spray_gun_finish.wav` plays when the gun's knob turns between gloss and matte. It is one detent of **"microwave switch knob click dial select turn satisfying mechanical control foley kitchen zoom-h5 xy-microphone_" by dimapain**: 7.274-7.600 s, 120 Hz high-pass, 0.2 s fade-out, 0.33 s. Source: https://freesound.org/s/862193/

`assets/shop-interior.glb` is the repository-authored workshop, exported from `models/shop-interior.blend`. Visual references and export instructions are recorded in `models/shop-interior.md`; no third-party model or photo textures are embedded.

`assets/fonts/PermanentMarker-Regular.ttf` is **Permanent Marker** by Font Diner, licensed under the Apache License 2.0 (`assets/fonts/LICENSE-PermanentMarker.txt`). Techs write fault tags with it. `assets/fonts/Caveat-Variable.ttf` is **Caveat** by The Caveat Project Authors, licensed under the SIL Open Font License 1.1 (`assets/fonts/OFL-Caveat.txt`). Customer notes and tech signatures use it. Both come from the Google Fonts repository (https://github.com/google/fonts).

`assets/sounds/shutter_open.wav` and `assets/sounds/shutter_close.wav` are shortened excerpts of **Electric shutter, opening** and **Electric shutter, closing** by **Joseph SARDIN / BigSoundBank (LaSonotheque)**, licensed **CC0 1.0**. They play once at the start of each delivery-hatch movement, on the `Shutter` mixer channel. The stop/impact falls near the end of the 0.9 s animation, followed by a short natural decay.

- Opening source: https://bigsoundbank.com/electric-shutter-opening-s1498.html (download: https://bigsoundbank.com/UPLOAD/mp3/1498.mp3); excerpt 27.10-28.15 s.
- Closing source: https://bigsoundbank.com/electric-shutter-closing-s1497.html (download: https://bigsoundbank.com/UPLOAD/mp3/1497.mp3); excerpt 25.20-26.45 s.
- Processing: decoded to mono 44.1 kHz, second-order 100 Hz high-pass, 8 ms fade-in and 40 ms fade-out, each peak-normalised to -2 dBFS, then stored as 16-bit PCM WAV (1.05 s opening, 1.25 s closing). Runtime trim is -6 dB; neither file loops.
- License: https://creativecommons.org/publicdomain/zero/1.0/

`assets/sounds/counter_bell.wav` is original synthesis for this project, generated by `tools/make_counter_bell.py` (inharmonic decaying partials and a short noise strike, mono 44.1 kHz 16-bit, 1.7 s); no third-party recording is used. Customers ring it when they reach the delivery hatch, on the `CounterBell` mixer channel.

`assets/visitor.glb` is the repository-authored kit of low-poly customers, exported from `models/visitor.blend` (see `models/visitor.md`); no third-party model or texture is embedded.
