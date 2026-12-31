# README.md

Always generate `README.md` from the validated [`unit.yml`](/developer/files/struct-unit-yml) manifest.

Describe what the Unit does, how to install it, and how to verify the first run in `search` and `docs`. The manifest also declares environment fields and topics.

## Generation

1. Sign in to the instance. On the **Tools** page, upload `unit.yml` in **Manifest validation**.
   - Through the API, send the file in the multipart `file` field of `POST /api/v1/manifests/validate`.
   - An empty array `[]` means validation succeeded. If the response lists errors, correct them and repeat validation.
2. Open **Tools → README generator**, and upload the same `unit.yml`.
   - Through the API, send it in the multipart `file` field of `POST /api/v1/manifests/readme` with a user token.
   - Save the generated Markdown as `README.md` at the repository root.
3. Repeat validation and generation after every change to `unit.yml`.

## What to fill in

- `search` contains the name, description, kind, and platforms.
- `docs.installation` and `docs.algorithm` explain setup and behavior. `docs.video` can set `link` and `preview`, `docs.schema` can set `link`, and `docs.images` and `docs.models` map captions to URLs.
- For a physical Unit, link the wiring diagram for the reference board in `docs.schema.link`. Link wiring diagrams for other boards in `docs.images`.
- The environment table shows the name, type, default, and description. The input and output tables show the topic, type, QoS, and description.
- The README lists input command names from `examples`. Use the UnitIO schema and message editor to inspect and send the payloads.

## Language and review

- In 1.8 send a user JWT in `x-auth-token` for both requests.
- The generator returns UTF-8 `text/markdown`.
- Section and table headings use the user's language saved on the instance, defaulting to English. Text from `unit.yml` stays in the author's language.

**What to check in the guide**

- Cover the steps from choosing an asset to receiving the first measurement.
- Specify the board, required environment settings, startup procedure and expected output.
- Use diagram and image URLs readers can open without signing in to your Git host.

See the [Wi-Fi Relay manifest](https://git.pepemoss.com/pepe/pepeunit/units/esp_idf/wifi_relay/-/blob/master/unit.yml) for an example.

1. Before publishing, open the result in a Markdown viewer and review the diff.
2. Check that defaults and examples contain no real passwords.
3. Make corrections in the manifest and regenerate the file.
