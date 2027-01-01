# Documentation, tools, and client information

Open the relevant section from the sidebar. Documentation and client information are available immediately. Sign in to your favorite instance to use Tools.

## Documentation

The documentation opens at [About Pepeunit](/introduction). A direct link opens the article it points to.

- The section tree is on the left. Select an arrow to reveal the articles in a section.
- On a phone, use the Sections button above the article to open the tree. On a very wide screen, the outline of the current article appears on the right.
- The close button takes you back to the home screen.

The link icon next to the article title copies the article address. The icons by headings copy links to their sections.

Documentation uses the Russian or English language selected in your [account settings](/user/account). The current article stays open when you change the language.

### Keyboard shortcuts

- `Ctrl+K` / `Cmd+K` or `/` opens documentation search
- `Ctrl+F` / `Cmd+F` opens search within the article

### Finding a field by name

1. For example, to look up `n_records_count`, search the documentation for that field.
2. Open the DataPipe article, then find the name within the article.
3. To share the relevant passage, copy the link next to the closest heading.

Keep the contents of your `.env` out of the message.

## Tools

Select [`unit.yml`](/developer/files/struct-unit-yml) or drop it on the tool card.

- `Manifest validation` shows field errors.
- `README generator` saves [`README.md`](/developer/files/struct-readme) for the Unit repository.

1. Take `unit.yml` from the tag you intend to install. Choose it in `Manifest validation`.
2. If the result includes errors, copy them and locate the named fields in the source YAML.
3. Correct the file and run the check again. Validation leaves the repository version unchanged.
4. Pass the validated manifest to the generator. Review the saved `README.md` before adding it to Git.
5. After publishing, [synchronize the repository](/user/repo#repo-card) to update the instance.

## About

The Pepeunit card displays the installed version. Select `Check updates` to see the result and read the release notes.

The native app can download the update package for the current platform when one is published.

- Separate sections list client installers, repositories, and communities.
- At the bottom of the page, you can copy the wallet addresses and download the CSV report. Select `Spending rules` to expand the text on the page.

The addresses under `Support the project` are for donations. To add funds to your instance account, copy the address from [Account → Wallet → Manage → Deposit](/user/account#ethereum-wallet).

### Installing updates

1. Before installing, make sure you saved your [private key](/user/account#overview).
2. Check the package platform and architecture. Linux AMD64 uses a `.tar.gz` archive and Android ARM64 uses an `.apk` file.

Available files vary by release.

The instance owner updates the web app. In a browser, the update check displays version information.
