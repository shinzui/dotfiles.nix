#!/usr/bin/env python3
"""Load private Rei API credentials at process startup, never during Nix evaluation."""
import json
import pathlib
import re
import sys


def credential_entries(path):
    entries = []
    for item in pathlib.Path(path).read_text().strip().split(','):
        token, separator, actor = item.strip().partition('=')
        token, actor = token.strip(), actor.strip()
        if not separator or not token or not actor:
            raise ValueError('invalid Rei API credential mapping')
        entries.append((token.strip(), actor.strip()))
    if len({token for token, _ in entries}) != len(entries):
        raise ValueError('duplicate Rei API credential mapping')
    return entries


def select_token(entries, actor):
    tokens = [token for token, identity in entries if identity == actor]
    if len(tokens) != 1:
        raise ValueError('Rei API credential actor must have exactly one mapping')
    return tokens[0]



def recorder_config(path):
    record = json.loads(pathlib.Path(path).read_text())
    fields = {"token": r"[A-Za-z0-9_-]{43}", "agent": r"agent_[0-7][0-9a-hjkmnp-tv-z]{25}",
              "performer": r"person_[0-7][0-9a-hjkmnp-tv-z]{25}",
              "space": r"space_[0-7][0-9a-hjkmnp-tv-z]{25}"}
    if not isinstance(record, dict) or not all(
        isinstance(record.get(key), str) and re.fullmatch(pattern, record[key])
        for key, pattern in fields.items()
    ):
        raise ValueError("invalid Rei recorder configuration")
    return record


def main(arguments):
    mode, path, *rest = arguments
    if mode == "recorder-token" and not rest:
        print(recorder_config(path)["token"])
        return
    entries = credential_entries(path)
    if mode == "token" and len(rest) == 1:
        print(select_token(entries, rest[0]))
    elif mode in ("policies", "tokens") and len(rest) <= 1:
        record = recorder_config(rest[0]) if rest else None
        policy = {
            "token": select_token(entries, "human"),
            "id": "workstation-owner", "revision": "1", "maxAgeSeconds": 3600,
            "profiles": {name: {"agentId": name, "principal": None, "version": None}
                         for name in ["claude-code", "codex"]},
        }
        policies = [policy]
        if record:
            actor = "agent:mori-rei-app:" + record["agent"]
            if any(existing == actor or token == record["token"] for token, existing in entries):
                raise ValueError("duplicate dedicated Rei recorder")
            entries.append((record["token"], actor))
            policies.append({
                "token": record["token"], "id": "mori-rei-app", "revision": "1",
                "profiles": {}, "maxAgeSeconds": 600,
                "actionRecording": {"spaceId": record["space"], "performerPrincipal": record["performer"],
                                    "allowUnlinkedHistory": True},
            })
        if mode == "policies":
            print(json.dumps(policies))
        else:
            print(",".join(f"{token}={actor}" for token, actor in entries))
    else:
        raise ValueError("invalid Rei API credential helper invocation")


if __name__ == '__main__':
    try:
        main(sys.argv[1:])
    except (ValueError, OSError):
        sys.exit('Rei API credential configuration could not be loaded')
