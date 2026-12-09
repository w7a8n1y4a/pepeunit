# Create a Unit

Open **Units → Create unit** or choose **Create unit** on the repository card.

1. Select a synchronized repository and a branch.
2. Set the name and visibility.
3. In **Updates**, select **Choose version** and pick a tag in manual mode with a valid `unit.yml`. For a local run, leave the release asset unset.
4. For automatic updates choose an asset name. The server selects the latest published tag on the branch that has `unit.yml` and a file with that name.
5. Select **Create**. Fill in required environment variables and download the [Unit files](/developer/files/struct-archive-update).

Change the branch, tag, or asset in the Unit settings. See [version selection and updates](/development-pepeunit/mechanics/update-system) for details.
