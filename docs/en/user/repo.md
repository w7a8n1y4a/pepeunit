# Repositories

A `Repo` presents branches and tags with a valid [`unit.yml`](/developer/files/struct-unit-yml) from GitLab or GitHub. To create a Unit in manual mode, choose one of those tags on the selected branch.

## Add

`Repositories` → `Add repository`:

Field | What to enter
-- | --
`Link` | An `http(s)` link ending in `.git`
`Platform` | `GitHub` or `GitLab`
`Public` / `Private` | A tap switches the access kind
`Name` and `Token` | These fields appear in the same form when you choose private access

Then `Add`. The token is stored on the instance [encrypted](/development-pepeunit/mechanics/cipher).

## Private Repo

A private `Repo` is visible in the list to everyone signed in, but it can be synchronized and `Unit` can be created from it only with your own credentials. Open `Credentials` on the repository page and enter your own name and token. See [Visibility](/development-pepeunit/mechanics/visibility).

## Repo card

In **Repositories**, search, filters, and page controls are above the cards. Search matches the repository URL and the `search` fields in an available version's `unit.yml`. When only development tags exist, search uses one of their manifests.

Action | What it does
-- | --
`Open in Git` | Below the repository card, opens the project on GitHub or GitLab
`unit.yml` | Name, type, platforms, and description from the manifest
`Create unit` | Opens [Unit creation](/user/unit/create-unit) from this `Repo`
`Synchronize repo` | Updates the local copy from Git
`Credentials` | Your own name and token, only for a private `Repo`
`Branches and versions` | Choose a branch, search for a tag, or turn on `Releases only`. Select a version to open its release or tag in Git
`Delete` | Only the creator, and only if the `Repo` has no `Unit`

If a new branch or tag is not in the list, tap `Synchronize repo`: the sync status is visible on the repository page. The `Repo` itself is updated every hour at `:30`, see the [Update system](/development-pepeunit/mechanics/update-system#repo-synchronization).

Each sync has a 64 MiB budget for version data and `unit.yml` files. The repository card shows an error if the sync exceeds that limit.
