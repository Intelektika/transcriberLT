# Intelektika Speech-to-Text Bash Client

A Bash script for submitting audio files to the [Intelektika
transcription
API](https://app.swaggerhub.com/apis/intelektika.lt/transkripcija/2.0.0),
polling the transcription job, downloading the transcript, and deleting the completed job's
server-side temporary data.

## Features

-   Uploads an audio file to Intelektika.
-   Captures the transcription ID returned by the upload endpoint.
-   Polls the job status until transcription completes or a timeout is
    reached.
-   Downloads the final TXT transcript.
-   Calls the API's server-side cleanup endpoint after successful
    downloads.
-   Removes local temporary working files on normal exit, errors, or
    interruption.
-   Keeps the original audio file and downloaded output files.

## Requirements

-   Bash
-   `curl`
-   `jq`
-   An API key accepted by the Intelektika transcription service

On Debian or Ubuntu:

``` bash
sudo apt update
sudo apt install curl jq
```

## Installation

Save the script as `transcribe.sh`, then make it executable:

``` bash
chmod +x transcribe.sh
```

Set your API key:

``` bash
export API_KEY="YOUR_INTELEKTIKA_ASR_API_KEY"
```

Do not commit API keys to GitHub or put a real key directly in the
script.

## Usage

``` bash
./transcribe.sh recording.wav
```

By default, the transcript is written beside the audio file with a
`.txt` extension. For example, `recording.wav` produces `recording.txt`.

### Configuration

  ------------------------------------------------------------------------
  Variable                                   Default Description
  --------------------- ---------------------------- ---------------------
  `API_KEY`                                 Required Intelektika API key

  `OUTPUT_FILE`           Input filename with `.txt` Transcript output
                                           extension path

  `SPEAKERS`                                     `1` Speaker-count value
                                                     sent during upload

  `POLL_INTERVAL`                                `5` Seconds between
                                                     status checks

  `MAX_WAIT`                                  `1800` Maximum polling time
                                                     in seconds

  ------------------------------------------------------------------------

Examples:

``` bash
# Set the speaker count
SPEAKERS=2 ./transcribe.sh interview.wav

# Poll every 10 seconds, with a 1-hour timeout
POLL_INTERVAL=10 MAX_WAIT=3600 ./transcribe.sh meeting.wav

# Choose a custom transcript path
OUTPUT_FILE=./transcripts/meeting-transcript.txt ./transcribe.sh meeting.wav
```

## API workflow

The script uses these routes:

  |Step                    |Method                  |Endpoint|
  |-----------------------|-------------|----------------------------|
  |Upload audio           | `POST`      |`/ausis/transcriber/upload` |
  |Check job status        |`GET`       |`/ausis/status.service/status/{transcriptionID}`                |
  |Download TXT transcript |`GET`       |`/ausis/result.service/result/{transcriptionID}/resultFinal.txt`|
  |Delete server-side job data |`DELETE`|`/ausis/clean.service/delete/{transcriptionID}                  |
 
Requests use this authorization header:

``` http
Authorization: Key YOUR_INTELEKTIKA_ASR_API_KEY
```

The upload request is multipart form data. The script sends
`numberOfSpeakers`, and `file` fields. Confirm these field
names and the upload response format against the current Swagger
definition for your API version.

The script currently expects the upload response to contain an ID in a
JSON field named `id`, `transcriptionId`, or `transcriptionID`, with a
plain-text fallback. It expects the status response to contain a
`status` field and treats `COMPLETED` as successful. Check the API
response schemas and adjust these names or values if your API returns a
different format.

## Cleanup behavior

The script performs two separate cleanup operations:

1.  **Server-side cleanup:** after the transcript, it calls:

    ``` http
    DELETE /ausis/clean.service/delete/{transcriptionID}
    ```

    The supplied API specification documents HTTP `200` as successful
    deletion and HTTP `500` as a service error.

2.  **Local cleanup:** temporary API response files are stored in a
    directory created by `mktemp -d`. An `EXIT` trap removes that
    directory when the script exits.

The script does not delete the source audio or downloaded
transcript/subtitle files. If a download fails, server-side cleanup is
not automatically attempted by the basic workflow; the transcription ID
is printed so the job can be investigated or cleaned up separately.

## Troubleshooting

-   **API key is missing:** export `API_KEY` before running the script.
-   **Audio file not found:** check the input path and filename.
-   **HTTP/API error:** check the API key, network connection, endpoint
    availability, and API response.
-   **Could not obtain transcription ID:** inspect the upload response
    and update the ID extraction logic to match the current API schema.
-   **Status never completes:** verify the status field and completion
    value; increase `MAX_WAIT` if necessary.
-   **Server cleanup fails:** keep the transcription ID and retry the
    documented DELETE endpoint after checking the API response.

## Security

-   Keep API keys in environment variables or a secret manager.
-   Do not commit API keys, private recordings, transcripts, or other
    sensitive data unless you have permission to publish them.
-   Consider adding audio, transcript, subtitle, and local secret/config
    files to `.gitignore` if they should not be tracked.

Example `.gitignore`:

``` gitignore
.env
*.wav
*.mp3
*.m4a
```

Add `*.txt` only if you also want Git to ignore all text files; doing so
can hide other useful project files.

## Copyright and License

Copyright © 2026 Intelektika.

The file **`transcribe.sh`**, as published in this GitHub repository, is made available under the **Creative Commons Attribution 4.0 International (CC BY 4.0)** license.

You may share and adapt `transcribe.sh`, including for commercial purposes, provided that you give appropriate credit to Intelektika, include a link to the license, and indicate whether changes were made.

**Attribution:**
- Copyright holder: Intelektika
- Licensed material: `transcribe.sh` only
- License: [Creative Commons Attribution 4.0 International](https://creativecommons.org/licenses/by/4.0/)

**Scope exclusions:** This license applies only to the `transcribe.sh` file as published in this repository. It does not apply to any other files in the repository, the Intelektika API or its services, API documentation or specifications, websites, names, logos, trademarks, or other materials. Those remain subject to their respective owners' rights and applicable terms.

This license notice does not imply that this repository, the script, or any related software is an official Intelektika product or is endorsed by Intelektika.

## Intelektika Lithuanian Speech Recognizer

The speech recognition engine behind this API is a Lithuanian automatic speech recognition (ASR) system developed by **Intelektika**. The recognizer is currently considered a **beta version** and remains under active development.

Please note that the current version does not include punctuation restoration or capitalization. Consequently, the output may lack punctuation marks, sentence capitalization, and capitalization of proper names. These features may be added in future versions.

### Model development and training data

The recognizer was **trained from scratch by Intelektika** using the publicly available **LIEPA-3 Lithuanian speech corpus**:

- [LIEPA-3 on Hugging Face](https://huggingface.co/datasets/i4tech/liepa3)
- [LIEPA-3 in the CLARIN-LT repository](https://clarin-repo.lt/items/0a04648e-ba4e-4e6f-9161-a2d01e8e9fdb)

We gratefully acknowledge the contributions of **Vilnius University, Vytautas Magnus University, and the Institute of the Lithuanian Language** to the creation of the corpus and the advancement of Lithuanian speech and language technology.

The Intelektika recognizer is an independently developed model. It was trained from scratch and is **not a fine-tuned, adapted, or derivative version of OpenAI Whisper, NVIDIA Parakeet, Qwen, or any other pre-existing speech recognition model**.

### Recognition performance

Intelektika evaluated its recognizer against several other speech recognition systems using internal Lithuanian test data representing different domains, recording environments, and speech styles.

The evaluation metric is **Word Error Rate (WER)**, expressed as a percentage. WER measures the rate of word-level recognition errors, including substitutions, deletions, and insertions. **A lower WER indicates better recognition accuracy.**

The table below presents the results for Whisper and Intelektika `mlf01` recognizer.

#### WER comparison

| Test set | Number of words | Whisper | Intelektika mlf01 |
|---|---:|---:|---:|
| SING | 2,111 | 21.98% | **1.28%** |
| ADAM | 250 | 17.60%  | **3.20%** |
| LRV | 24,971 | 33.17% | **6.10%** |
| SPEK | 8,267 | 39.48% | **7.95%** |
| TVR | 15,953 | 30.22% | **8.36%** |
| TEL | 4,610 | 48.94% | **10.28%** |
| PRIV | 7,185 | 67.77% | **20.39%** |

#### Test set descriptions

- **SING** — Studio-quality speech recorded for text-to-speech (TTS) purposes.
- **ADAM** — Podcast-quality speech.
- **LRV** — Lithuanian government deliberations.
- **SPEK** — Audio of drama performances broadcasted over radio.
- **TVR** — Broadcast discussion forums on television and radio.
- **TEL** — Conversational telephone speech.
- **PRIV** — Private conversations recorded in far-field microphone conditions using a dictaphone.

#### Evaluation notes

These figures represent Intelektika's internal evaluation results on the test sets described above. They should not be interpreted as a universal ranking of the systems or a guarantee of performance on arbitrary recordings. Recognition accuracy may vary depending on audio quality, speakers, speaking style, vocabulary, domain, and recording environment.

The recognizer is under active development, and its performance and capabilities may change in subsequent versions.
