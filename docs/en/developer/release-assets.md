# Release assets

To update the program through the instance, publish a GitHub or GitLab release for a tag with a valid [`unit.yml`](/developer/files/struct-unit-yml) and attach the program file.

Attach an executable or a program archive. The Python SDK extracts ZIP, TAR, TGZ, and TAR.GZ.

Use a consistent asset or link name across releases for each platform, such as `linux-x86_64.zip`. Synchronize again and select it in the Unit settings. GitLab uses release links to published files, such as files in the Generic Package Registry. GitHub uses uploaded release assets.

The [Update](/developer/mqtt/default-mqtt-command#update) command supplies the tag name, asset name, and download URL.
