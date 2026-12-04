# Creating a Unit

A Unit is the instance record for a device or program. It links a [repository](/user/repo), a selected version, its environment, and its token. Sign in and choose a repository with [`unit.yml`](/developer/files/struct-unit-yml) in the selected version.

Open `Units` → `Create unit` or tap `Create unit` on a repository card.

Cell | What to set
-- | --
`Select repository` | The Git repository. The search offers a `With manifest` filter
`Name` | 4 to 20 ASCII letters, digits, or the characters `_`, `.`, and `-`
`Visibility` | `Public`, `Internal`, or `Private`. Internal is the default. See [Visibility](/development-pepeunit/mechanics/visibility)
`Branch` | The branch to select a version from
`Updates` | The update mode, tag or commit, and platform
`Create` | Creates the Unit and its inputs and outputs

## Updates

- `Auto update` follows the branch tip or the latest eligible tag when the tags-only option is enabled.
- `Manual` pins a commit. Select a commit again after changing the branch.
- Select a platform for compiled Units. Automatic updates for compiled Units use tagged releases with a build for that platform. The selected manifest specifies the execution type in `search.execution_type`.

You can change the selection later in the Unit's `Settings`. See how the server selects a commit and when the device receives a command in the [update system](/development-pepeunit/mechanics/update-system).

## After creation

The server creates [inputs and outputs](/user/unit/io) from the manifest and the contract dictionary. Fill in the environment, download the files, and [run the Unit on the device](/user/unit/create-physic-unit).
