# Program archives

In the client, open `Control unit` → `Program files`. The server builds the archive for the Unit's selected commit. Its creator and the Unit itself can download the archive from the API with a token.

## Contents

Unit | Files
-- | --
Interpreted | The Git program subject to [`.pepeignore`](/developer/files/struct-pepeignore) and generated [`.env`](/developer/files/struct-env-json)
Compiled | Generated `.env`. The binary comes from the [platform release](/developer/release-assets)

Fetch [`io_topics.yml`](/developer/files/struct-io-topics-yml) separately at startup and when applying a topic update command.

## Formats

Relative to `/pepeunit/api/v1`, use `GET /units/firmware/zip/{uuid}`, `GET /units/firmware/tar/{uuid}`, or `GET /units/firmware/tgz/{uuid}`.

For `tgz`, the server compresses TAR through zlib. The defaults are `wbits=9` and `level=9`. The `wbits` parameter controls the wrapper and window size. Values 9 through 15 produce zlib, 25 through 31 produce gzip, and -15 through -9 produce raw DEFLATE. The level accepts -1 and integers from 0 to 9. Select a decompressor that matches the request parameters.
