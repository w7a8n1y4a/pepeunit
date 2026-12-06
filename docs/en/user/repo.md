# Repositories

A `Repo` presents branches and tags with a valid [`unit.yml`](/developer/files/struct-unit-yml) from GitLab or GitHub. To create a Unit in manual mode, choose one of those tags on the selected branch.

## Add

`Repositories` → `Add repository`:

Cell | What to enter
-- | --
`Link` | An `http(s)` link ending in `.git`
`Platform` | `GitHub` or `GitLab`
`Public` / `Private` | A tap switches the access kind
`Credentials` | For a private `Repo`: a user name and an access token

Then `Add`. The token is stored on the instance [encrypted](/development-pepeunit/mechanics/cipher).

## Private Repo

A private `Repo` is visible in the list to everyone signed in, but it can be synchronized and `Unit` can be created from it only with your own credentials. Open the `Repo` → `Credentials` and enter your own name and token. See [Visibility](/development-pepeunit/mechanics/visibility).

## Repo card

Use **Repositories → Search** to filter by visibility and manifest availability. Search matches the repository URL and the `search` fields from the manifest of the version shown on the **Versions** cell. When only development tags exist, search uses one of their manifests.

Cell | What it does
-- | --
`Summary` | Branches and indexed `unit.yml` details when available. You can copy the repository link
`Create unit` | Opens [Unit creation](/user/unit/create-unit) from this `Repo`
`Synchronize repo` | Updates the local copy from Git
`Credentials` | Your own name and token, only for a private `Repo`
`Branches` | Open the versions available on a branch
`Versions` | Search by tag name, browse pages, and filter to published releases. The cell shows the latest published tag with assets and its asset count
`Delete` | Only the creator, and only if the `Repo` has no `Unit`

If a new branch or tag is not in the list, tap `Synchronize repo`: the sync status is visible on the cell. The `Repo` itself is updated every hour at `:30`, see the [Update system](/development-pepeunit/mechanics/update-system#repo-synchronization).
