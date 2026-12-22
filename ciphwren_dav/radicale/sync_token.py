"""Sync tokens for the WebDAV sync-collection report (RFC 6578).

A token names the state of a collection: the etag of every item, by href. Each state is kept in a file
named after its token, so a later sync can list what changed since then: new and changed items, and
the hrefs that are gone (reported as deleted).
"""

import contextlib
import hashlib
import json
import os
import re
import tempfile
import time
from typing import Dict, Iterable, List, Optional, Tuple

from ciphwren_dav import config

TOKEN_PREFIX = "http://radicale.org/ns/sync/"
# Like Radicale: a state not used for this long is deleted, and a client with that token syncs everything again.
MAX_AGE = 30 * 24 * 60 * 60

_TOKEN_NAME_REGEX = re.compile(r"^[0-9a-f]{64}$")


def _token_folder(collection_path: str) -> str:
    name = hashlib.sha256(collection_path.encode()).hexdigest()
    return os.path.join(config.DATA_DIR, "sync-tokens", name)


def _token_name(state: Dict[str, str]) -> str:
    digest = hashlib.sha256()
    for href in sorted(state):
        digest.update("{}/{}\n".format(href, state[href]).encode())
    return digest.hexdigest()


def _load_state(folder: str, token_name: str, old_token: str) -> Dict[str, str]:
    try:
        with open(os.path.join(folder, token_name), encoding="utf-8") as f:
            state = json.load(f)
    except (FileNotFoundError, ValueError) as e:
        raise ValueError("Token not found: %r" % old_token) from e
    if not isinstance(state, dict):
        raise ValueError("Token not found: %r" % old_token)
    return state


def _save_state(folder: str, token_name: str, state: Dict[str, str]):
    path = os.path.join(folder, token_name)
    if os.path.exists(path):
        # Keep a state in use from being cleaned up
        with contextlib.suppress(FileNotFoundError):
            os.utime(path)
        return

    os.makedirs(folder, exist_ok=True)
    fd, tmp_path = tempfile.mkstemp(dir=folder, prefix=".tmp-")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(state, f)
        os.replace(tmp_path, path)
    except BaseException:
        with contextlib.suppress(FileNotFoundError):
            os.remove(tmp_path)
        raise

    _clean_up(folder)


def _clean_up(folder: str):
    oldest = time.time() - MAX_AGE
    for entry in os.scandir(folder):
        with contextlib.suppress(FileNotFoundError):
            if entry.stat().st_mtime < oldest:
                os.remove(entry.path)


def sync(collection_path: str, etags: Iterable[Tuple[str, str]], old_token: Optional[str]) -> Tuple[str, List[str]]:
    """Return the current sync token of a collection and the hrefs changed since ``old_token``.

    ``etags`` gives the href and etag of every item in the collection. Without ``old_token`` every
    href is returned. A malformed or unknown ``old_token`` raises ValueError, so the client syncs
    everything again.
    """
    old_token_name = ""
    if old_token:
        if not old_token.startswith(TOKEN_PREFIX):
            raise ValueError("Malformed token: %r" % old_token)
        old_token_name = old_token[len(TOKEN_PREFIX) :]
        if not _TOKEN_NAME_REGEX.match(old_token_name):
            raise ValueError("Malformed token: %r" % old_token)

    state = dict(etags)
    token_name = _token_name(state)
    token = TOKEN_PREFIX + token_name
    folder = _token_folder(collection_path)
    if token_name == old_token_name:
        _save_state(folder, token_name, state)
        return token, []

    old_state = _load_state(folder, old_token_name, old_token) if old_token_name else {}
    _save_state(folder, token_name, state)

    changes = [href for href, etag in state.items() if old_state.get(href) != etag]
    changes.extend(href for href in old_state if href not in state)
    return token, changes
