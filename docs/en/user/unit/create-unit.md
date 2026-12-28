# Create a Unit

Open **Units → Create unit** or choose **Create unit** on the repository card.

1. Select a synchronized repository. If you opened the form from a repository card, that repository is already selected.
2. Enter a name of 4–20 characters using Latin letters, digits, dots, hyphens and underscores. On 1.6 instances, also select the visibility.
3. Choose a branch in **Updates**. The form selects it automatically if there is only one branch. Auto-update is on by default. In **Firmware**, choose the release asset for the Unit's platform. The server selects the latest published tag on the branch with a valid `unit.yml` and a file with that name.
4. To choose a tag manually, turn off auto-update and select **Choose version** in **Firmware**. For a local run, you can leave the release asset unset.
5. Select **Create**, fill in the required environment variables, then open [**Installation**](/user/unit/create-physic-unit#installation).

Change the branch, tag, or asset in the Unit settings. See [version selection and updates](/development-pepeunit/mechanics/update-system) for details.
