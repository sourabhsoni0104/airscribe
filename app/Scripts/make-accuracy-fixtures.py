#!/usr/bin/env python3
"""Generate a reproducible, synthetic ASR smoke corpus using macOS speech.

No microphone or user recordings are read. Real recordings can be added to the
manifest separately; synthetic speech is not evidence of real-world parity.
"""

import argparse
import json
from pathlib import Path
import subprocess

CASES = [
    ("ordinary", "Please send the revised report to the engineering team before Thursday."),
    ("negation", "Do not delete the original recording. Keep it until I approve the final version."),
    ("meaning", "I would rather stay home. Raise your right hand. We sent it to many people."),
    ("technical", "Open AirScribe and check the PostgreSQL connection before restarting Kubernetes."),
    ("question", "Can you explain why the deployment failed and whether we should roll it back?"),
    ("correction", "Schedule the meeting for Tuesday, no wait, Thursday afternoon."),
]

CODE_CASES = [
    ("code-assignment", "const camel case user name equals double quote Sam double quote semicolon", 'const userName = "Sam";'),
    ("code-call", "camel case fetch user open parenthesis snake case user id close parenthesis semicolon", "fetchUser(user_id);"),
    ("code-comparison", "if open parenthesis count greater than or equal to ten close parenthesis", "if (count >= 10)"),
    ("code-literal", "const literal plus equals double quote um plus double quote semicolon", 'const plus = "um plus";'),
]

CORE_CODE_CASES = [
    ("code-number", "let camel case item count equals five semicolon", "let itemCount = 5;"),
    ("code-snake", "let snake case max retries equals three semicolon", "let max_retries = 3;"),
    ("code-string", "message equals double quote hello world double quote semicolon", 'message = "hello world";'),
    ("code-word", "let literal plus equals five semicolon", "let plus = 5;"),
]

CODE_CONTEXT = "Spoken source code commands: const; let; camel case; snake case; pascal case; double quote; single quote; open parenthesis; close parenthesis; semicolon; literal."


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=Path("/tmp/airscribe-accuracy"))
    parser.add_argument("--voices", nargs="+", default=["Samantha", "Aman"])
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    fixtures = []
    for voice in args.voices:
        for name, reference, expected_code in [(name, text, None) for name, text in CASES] + CORE_CODE_CASES + CODE_CASES:
            identifier = f"{voice}-{name}"
            audio = args.output / f"{identifier}.aiff"
            pending = args.output / f"{identifier}.pending.aiff"
            subprocess.run(["say", "-v", voice, "-r", "175", "-o", str(pending), reference], check=True)
            pending.replace(audio)
            fixtures.append({"id": identifier, "audioPath": str(audio.resolve()),
                             "reference": reference, "language": "en",
                             "context": CODE_CONTEXT if expected_code else "AirScribe, PostgreSQL, Kubernetes",
                             "expectedCode": expected_code,
                             "stress": name in {case[0] for case in CODE_CASES}})
    manifest = {"fixtures": fixtures, "maximumWordErrorRate": 0.05}
    path = args.output / "manifest.json"
    pending_manifest = args.output / "manifest.pending.json"
    pending_manifest.write_text(json.dumps(manifest, indent=2) + "\n")
    pending_manifest.replace(path)
    print(f"Generated {len(fixtures)} synthetic fixtures: {path}")


if __name__ == "__main__":
    main()
