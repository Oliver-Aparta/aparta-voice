# Drittkomponenten

Aparta Voice enthält oder lädt auf Wunsch folgende Komponenten. Dieselbe Liste zeigt die App unter Einstellungen → Rechtliches (`ThirdPartyNotices` in `Sources/ApartaVoiceCore/Legal.swift`). Die Volltexte liegen in `resources/licenses/` und werden nach `Contents/Resources/licenses/` in die App kopiert; `scripts/verify-app.sh` prüft das.

Stand der Prüfung: 20.11.2026. Lizenzangaben der Modelle an der Quelle (Hugging-Face-Model-Card und Metadaten) abgeglichen.

## In der App enthalten

| Komponente | Urheber | Lizenz | Quelle | Hinweis |
|---|---|---|---|---|
| transcribe.cpp v0.4.1 | The transcribe.cpp authors | MIT ([Text](resources/licenses/transcribe.cpp.txt)) | https://github.com/handy-computer/transcribe.cpp | Framework in der App, Swift-Wrapper unverändert in `Vendor/TranscribeCpp` |
| ggml | The ggml authors | MIT ([Text](resources/licenses/ggml.txt)) | https://github.com/ggml-org/ggml | Teil des transcribe.cpp-Frameworks |
| miniz | Rich Geldreich, RAD Game Tools, Valve Software | MIT ([Text](resources/licenses/miniz.txt)) | https://github.com/richgel999/miniz | Teil des transcribe.cpp-Frameworks |
| Silero VAD | Silero Team | MIT ([Text](resources/licenses/silero-vad.txt)) | https://github.com/snakers4/silero-vad | Teil des transcribe.cpp-Frameworks |
| DM Sans | The DM Sans Project Authors | SIL OFL 1.1 ([Text](resources/licenses/dm-sans-ofl.txt)) | https://github.com/googlefonts/dm-fonts | Schrift in der App |

## Nur auf Wunsch geladen (nicht Teil der App)

| Modell | Urheber | Lizenz | Quelle | Herkunft und Änderungen |
|---|---|---|---|---|
| Parakeet TDT 0.6B v3 | NVIDIA | CC BY 4.0 | https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3 | Geladen aus https://huggingface.co/handy-computer/parakeet-tdt-0.6b-v3-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Parakeet Ultra | Moondream (M87 Labs), basierend auf Parakeet TDT 0.6B v3 von NVIDIA | CC BY 4.0 | https://huggingface.co/moondream/parakeet-ultra | Von Moondream nachtrainierte Fassung des NVIDIA-Modells. Geladen aus https://huggingface.co/handy-computer/parakeet-ultra-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Canary 180M Flash | NVIDIA | CC BY 4.0 | https://huggingface.co/nvidia/canary-180m-flash | Geladen aus https://huggingface.co/handy-computer/canary-180m-flash-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Canary 1B v2 | NVIDIA | CC BY 4.0 | https://huggingface.co/nvidia/canary-1b-v2 | Geladen aus https://huggingface.co/handy-computer/canary-1b-v2-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Qwen3-ASR 0.6B | Qwen Team, Alibaba Cloud | Apache 2.0 | https://huggingface.co/Qwen/Qwen3-ASR-0.6B | Geladen aus https://huggingface.co/handy-computer/Qwen3-ASR-0.6B-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Qwen3-ASR 1.7B | Qwen Team, Alibaba Cloud | Apache 2.0 | https://huggingface.co/Qwen/Qwen3-ASR-1.7B | Geladen aus https://huggingface.co/handy-computer/Qwen3-ASR-1.7B-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Cohere Transcribe | Cohere Labs | Apache 2.0 | https://huggingface.co/CohereLabs/cohere-transcribe-03-2026 | Geladen aus https://huggingface.co/handy-computer/cohere-transcribe-03-2026-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Whisper Large v3 Turbo | OpenAI | MIT | https://huggingface.co/openai/whisper-large-v3-turbo | Geladen aus https://huggingface.co/handy-computer/whisper-large-v3-turbo-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Parakeet Primeline | primeline, basierend auf NVIDIA Parakeet TDT 0.6B v3 | CC BY 4.0 | https://huggingface.co/primeline/parakeet-primeline | Geladen aus https://huggingface.co/handy-computer/parakeet-primeline-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Canary 1B Flash | NVIDIA | CC BY 4.0 | https://huggingface.co/nvidia/canary-1b-flash | Geladen aus https://huggingface.co/handy-computer/canary-1b-flash-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Granite Speech 4.1 2B | IBM | Apache 2.0 | https://huggingface.co/ibm-granite/granite-speech-4.1-2b | Geladen aus https://huggingface.co/handy-computer/granite-speech-4.1-2b-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Voxtral Mini 3B | Mistral AI | Apache 2.0 | https://huggingface.co/mistralai/Voxtral-Mini-3B-2507 | Geladen aus https://huggingface.co/handy-computer/Voxtral-Mini-3B-2507-gguf: von handy-computer in GGUF umgewandelt und auf Q4_K_M quantisiert. Aparta Voice verändert die Datei nicht. |
| Voxtral Mini 4B Realtime | Mistral AI | Apache 2.0 | https://huggingface.co/mistralai/Voxtral-Mini-4B-Realtime-2602 | Geladen aus https://huggingface.co/handy-computer/Voxtral-Mini-4B-Realtime-2602-gguf: von handy-computer in GGUF umgewandelt und auf Q4_K_M quantisiert. Aparta Voice verändert die Datei nicht. |
| Whisper Large v3 | OpenAI | Apache 2.0 | https://huggingface.co/openai/whisper-large-v3 | Geladen aus https://huggingface.co/handy-computer/whisper-large-v3-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Whisper Medium | OpenAI | Apache 2.0 | https://huggingface.co/openai/whisper-medium | Geladen aus https://huggingface.co/handy-computer/whisper-medium-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Whisper Small | OpenAI | Apache 2.0 | https://huggingface.co/openai/whisper-small | Geladen aus https://huggingface.co/handy-computer/whisper-small-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Whisper Base | OpenAI | Apache 2.0 | https://huggingface.co/openai/whisper-base | Geladen aus https://huggingface.co/handy-computer/whisper-base-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Canary-Qwen 2.5B | NVIDIA | CC BY 4.0 | https://huggingface.co/nvidia/canary-qwen-2.5b | Geladen aus https://huggingface.co/handy-computer/canary-qwen-2.5b-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Granite Speech 5.0 TurboCTC | IBM | Apache 2.0 | https://huggingface.co/ibm-granite/granite-speech-5.0-470m-turboctc | Geladen aus https://huggingface.co/handy-computer/granite-speech-5.0-470m-turboctc-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Parakeet 110M | NVIDIA | CC BY 4.0 | https://huggingface.co/nvidia/parakeet-tdt_ctc-110m | Geladen aus https://huggingface.co/handy-computer/parakeet-tdt_ctc-110m-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Moonshine Base | Useful Sensors | MIT | https://huggingface.co/UsefulSensors/moonshine-base | Geladen aus https://huggingface.co/handy-computer/moonshine-base-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| GigaAM v3 | SberDevices (ai-sage) | MIT | https://huggingface.co/ai-sage/GigaAM-v3 | Geladen aus https://huggingface.co/handy-computer/gigaam-v3-e2e-rnnt-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Breeze ASR 25 | MediaTek Research | Apache 2.0 | https://huggingface.co/MediaTek-Research/Breeze-ASR-25 | Geladen aus https://huggingface.co/handy-computer/Breeze-ASR-25-gguf: von handy-computer in GGUF umgewandelt und auf Q8_0 quantisiert. Aparta Voice verändert die Datei nicht. |
| Whisper base, small, large-v3-turbo (ggml) | OpenAI (Modelle), Georgi Gerganov (ggml-Umwandlung) | MIT | https://huggingface.co/ggerganov/whisper.cpp | Ins ggml-Format umgewandelt (Georgi Gerganov), sonst unverändert aus dem genannten Repository. |

CC BY 4.0: https://creativecommons.org/licenses/by/4.0/legalcode.de · Apache 2.0: https://www.apache.org/licenses/LICENSE-2.0 · MIT: https://opensource.org/license/mit

Lizenzangaben der Katalogmodelle am 21.11.2026 an der Quelle geprüft (Hugging-Face-Metadaten des Originalmodells und der GGUF-Fassung). Aufgenommen sind nur Lizenzen, die Weitergabe und kommerzielle Nutzung erlauben; Modelle mit CC BY-NC, CC BY-SA oder „other“ fehlen bewusst. Cohere Transcribe ist im Original-Repository zugangsbeschränkt (Bedingungen bestätigen), die GGUF-Fassung nicht; die Lizenz ist in beiden Apache 2.0.

Eigene Modelle (Datei oder Hugging-Face-Link) lädt der Nutzer selbst; für deren Lizenz ist er selbst verantwortlich.

Die Lizenz der Modelle gilt für die Modelldateien, nicht für Aparta Voice und nicht für deine Diktate.

## Nicht mitgeliefert

- **whisper-cli (whisper.cpp, MIT):** Optional. Du installierst es selbst, z. B. mit `brew install whisper-cpp`; Aparta Voice ruft es nur auf.
- **Apple-Frameworks** (SpeechAnalyzer, Foundation Models u. a.): Teil von macOS. Für Apple Intelligence gelten Apples „Acceptable use requirements for the Foundation Models framework“.
- **Lokale Dienste** wie Ollama, LM Studio oder VoiceStudio: separate Programme mit eigenen Lizenzen.
