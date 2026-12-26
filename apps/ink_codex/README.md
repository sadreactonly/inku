# InkCodex

Run `sh build.sh codex` and extract `build/InkCodex.zip` to Kindle storage.
Keep the existing Kindle Finder Codex pairing under
`koreader/plugins/codex.koplugin` or `.adds/koreader/plugins/codex.koplugin`.
The app reads pairing.json and bridge.pem in place. Never include them in a build.
The simulator uses the Mac's Kindle Finder pairing in Application Support.

Enable the Codex bridge in Kindle Finder and keep the Mac awake on the same
Wi-Fi. Use Refresh after starting the bridge. If it restarts, return to the
conversation list and refresh before reopening a chat. Pair again if the
address or certificate changes.

Tap a title to read the latest message. Older and Newer page through messages
and fetch history in batches. Start goes to the beginning of this batch.
Latest returns to the newest message. Use Done to accept a keyboard draft,
then Send to submit to the existing thread in read-only mode. Pending turns
are checked every four seconds for up to 75 checks. After a connection error,
check Latest before retrying. Drafts are in memory only.

The reader supports a Markdown subset with headings, list markers, quotes,
links as text and shaded fenced code. Long lines wrap. The keyboard is
single-line. This client does not create threads or approve tool actions.
