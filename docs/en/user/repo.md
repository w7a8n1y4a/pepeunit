# Repositories

A `Repo` presents branches and tags with a valid [`unit.yml`](/developer/files/struct-unit-yml) from GitLab or GitHub. To create a Unit in manual mode, choose one of those tags on the selected branch.

## Add

Search **Repositories** for the project URL. If it already has a card, open it.

For a new project, copy the HTTPS clone URL from Git, for example `https://github.com/example/weather.git`. Leave out usernames, tokens, query parameters and fragments such as `#...`.

Select **Add repository** and fill in the form.

| Field | What to enter |
| --- | --- |
| `Repository URL` | An `http(s)` link ending in `.git` |
| `Platform` | `GitHub` or `GitLab` |
| `Public` / `Private` | A tap switches the access kind |
| `Username` and `Access token` | These fields appear in the same form when you choose private access |

Select **Add**. Wait for the first sync to finish and check the branches and versions.

The instance stores your [encrypted token](/development-pepeunit/mechanics/cipher).

## Private Repo

Anyone signed in to the instance can see a private `Repo` card. Each user needs their own credentials to sync it or create a Unit.

Open **Credentials**, enter your Git hosting username and a personal access token with read access to the project, then select **Save**.

See [Visibility](/development-pepeunit/mechanics/visibility).

### If Git rejects the request

- If the Git host rejects the request, check the token's expiry date and access to this particular project. After replacing a token, sync again.
- If a public GitHub project reports a credential error, send the project URL and error code to your instance administrator. Keep the token out of the report.

## Repo card

In **Repositories**, search, filters, and page controls are above the table.

Search matches the repository URL and the `search` fields in an available version's `unit.yml`. When only development tags exist, search uses one of their manifests.

| Action | What it does |
| --- | --- |
| `Open in Git` | Below the repository card, opens the project on GitHub or GitLab |
| `unit.yml` | Name, type, platforms, and description from the manifest |
| `Create unit` | Opens [Unit creation](/user/unit/create-unit) from this `Repo` |
| `Refresh` | Reloads the latest information available on the instance |
| `Synchronize repo` | Updates the local copy from Git |
| `Credentials` | Your own name and token, only for a private `Repo` |
| `Branches and versions` | Choose a branch, search for a tag, or turn on `Releases only`. Select a version to open its release or tag in Git |
| `Delete` | Only the creator, and only if the `Repo` has no `Unit` |

:::tip
Starting with 1.7, an instance administrator or owner can enable **Block unit creation** for a project. This disables the creation button.

Choose a different repository or contact the administrator.
:::

## If a version is missing

1. Open **Branches and versions**, choose the branch, clear the search and turn off **Releases only**. A development tag can exist without a published release.
2. Select **Synchronize repo**. The card shows the sync status. The instance also syncs repositories every hour at `:30`. See the [update system](/development-pepeunit/mechanics/update-system#repo-synchronization).
3. After a successful sync, check `unit.yml` on that exact tag. Auto-update also requires a matching file in a published release.

Each sync has a 64 MiB budget for version data and `unit.yml` files. The repository card shows an error if the sync exceeds that limit.
