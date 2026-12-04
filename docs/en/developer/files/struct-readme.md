# README.md

Describe what the Unit does, how to install it, and how to verify the first run. The [`unit.yml`](/developer/files/struct-unit-yml) manifest stores that information in `search` and `docs` and declares environment fields and topics.

## Generation

Sign in to the instance. Open `Library` → `Tools` → `README generator` and choose or drop `unit.yml`. The client downloads `README.md`. The API equivalent is `POST /pepeunit/api/v1/unit_manifests/readme` with a user token and a multipart `file` field. A successful response contains Markdown.

## What to fill in

- `search` contains the name, description, kind, execution mode, and platforms.
- `docs.installation` and `docs.algorithm` explain setup and behavior. `docs.video` can set `link` and `preview`, `docs.schema` can set `link`, and `docs.images` and `docs.models` map captions to URLs.
- User field `description` and `example` values show what to enter and what messages to expect.

If generation returns an error, run `Validate manifest` and fix the reported fields. Add the generated README at the repository root.
