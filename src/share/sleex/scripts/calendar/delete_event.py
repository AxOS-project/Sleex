#!/usr/bin/env python3
import sys

from khal.cli_utils import build_collection
from khal.settings import get_config

uid = sys.argv[1]
collection = build_collection(get_config(), None)
# search() is a substring match, so keep only the event with exactly this UID
events = {(e.href, e.calendar): e for e in collection.search(uid) if e.uid == uid}
if not events:
    sys.exit(f"no event with UID {uid}")
for event in events.values():
    collection.delete(event.href, event.etag, event.calendar)
