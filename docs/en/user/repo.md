# Repositories

A `Repo` is a local copy of a Git repository from GitLab or GitHub. The selected commit must contain [`unit.yml`](/developer/files/struct-unit-yml) to create a Unit. [Preparing the repository](/developer/alg-create-unit).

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

In `Repositories` → `Search`, filter repositories by visibility and manifest availability. The search field matches the address and indexed `search` fields from the manifest. The card shows the access kind and the number of linked Units. The server indexes `unit.yml` from the most recent tag by date, or from the default branch HEAD when there are no tags. A manifest validation error appears on the card after synchronization.

Cell | What it does
-- | --
`Summary` | Checkout size, branches, releases, and indexed `unit.yml` details when available. You can copy the repository link
`Create unit` | Opens [Unit creation](/user/unit/create-unit) from this `Repo`
`Synchronize repo` | Updates the local copy from Git
`Credentials` | Your own name and token, only for a private `Repo`
`Branches` | The list of branches
`Delete` | Only the creator, and only if the `Repo` has no `Unit`

If a new branch or commit is not in the list, tap `Synchronize repo`: the sync status is visible on the cell. The `Repo` itself is updated every hour at `:30`, see the [Update system](/development-pepeunit/mechanics/update-system#repo-synchronization).
