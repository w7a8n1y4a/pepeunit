# README.md

Always generate `README.md` from the validated [`unit.yml`](/developer/files/struct-unit-yml) manifest. Describe what the Unit does, how to install it, and how to verify the first run in `search` and `docs`. The manifest also declares environment fields and topics.

## Generation

1. On the **Tools** page, upload `unit.yml` in **Manifest validation**. Correct any errors and repeat validation. Through the API, send the file in the multipart `file` field of `POST /api/v1/manifests/validate`. An empty array `[]` means validation succeeded.
2. Sign in to the instance, open **Tools → README generator**, and upload the same `unit.yml`. Through the API, send it in the multipart `file` field of `POST /api/v1/manifests/readme` with a user token. Save the generated Markdown as `README.md` at the repository root.
3. Repeat validation and generation after every change to `unit.yml`.

## What to fill in

- `search` contains the name, description, kind, and platforms.
- `docs.installation` and `docs.algorithm` explain setup and behavior. `docs.video` can set `link` and `preview`, `docs.schema` can set `link`, and `docs.images` and `docs.models` map captions to URLs.
- User field `description` and `example` values show what to enter and what messages to expect.
