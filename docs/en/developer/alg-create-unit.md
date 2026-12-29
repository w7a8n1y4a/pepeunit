# Developing with an agent

1. Choose the instructions for your task.
   - Use [AGENTS.md for Units](/developer/unit/AGENTS) for a program or firmware.
   - Use [AGENTS.md for SDKs](/developer/libraries/AGENTS) to create or modify a client library.
2. Select `.md` in the article and save the source it opens as `AGENTS.md` in the root of your repository.
3. Open the repository in your coding agent. Specify the target platform and describe what to implement and verify.

## From idea to first installation

1. **Goal.** Describe an input, an output and an observable result.
   - A sensor might publish temperature in `Cel` every 10 seconds.
   - The `set_sampling` input starts and stops sampling. The `SAMPLE_INTERVAL` setting controls the interval.
2. **Platform.** Choose an [SDK](/developer/libraries/framework) and target board or operating system. Build the SDK example with a dedicated test Unit.
   - See [universal_test_unit](https://git.pepemoss.com/pepe/pepeunit/units/universal_test_unit/-/blob/master/unit.yml) for a V1 contract.
3. **Contract.** Create a [repository](/developer/files/struct-git-repo) and [manifest](/developer/files/struct-unit-yml).
   - Explain setup in `docs.installation`, describe behavior in `docs.algorithm` and provide working messages in `examples`.
   - Validate the manifest and [generate the README](/developer/files/struct-readme).
4. **Publication.** Build the program. Publish a tag containing the manifest and attach a [release asset](/developer/release-assets).
   - Sync the repository, create a Unit, configure its environment and download the [installation files](/developer/files/struct-archive-update).
5. **Verification.** Check startup, the tag in `state` and both directions of communication.
   - Change the interval with `EnvUpdate`, restart the device and take the broker offline briefly. Verify that communication resumes with the new settings.

:::warning Unit credentials
Give the coding agent a manifest and examples with fictitious values. The complete `.env` contains keys and a token. Provision it directly on the test device.
:::
