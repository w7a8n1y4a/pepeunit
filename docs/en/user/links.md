# Links

A link forwards new messages from one Unit's output to another Unit's input. For example, a sensor publishes temperature on `temperature` and a controller expects a number in °C on `room_temperature`.

Both devices keep using their own [topics](/user/unit/io). The server forwards the messages.

| Where the endpoints are | What to do in 1.7 |
| --- | --- |
| You own both Units on one instance | Create an internal link |
| Another user owns the input on the same instance | Sign a proposal and wait for the input owner to sign |
| The Units are on different instances | Check mutual trust and sign at both ends, even if you own both Units |

## Internal link

1. Choose the [favorite instance](/user/network#favorite-instance) that hosts your output. Open `Links` → `Create link` → `Internal`.
2. Under `Output`, find your Unit by name. Select it, then find the topic. On a phone, scroll down to `Input`.
3. Select the recipient's Unit and topic. To find another user's input, switch `Mine` to `All`.
4. For your own topics, select `Create link`. If the recipient must approve, [review the proposal](#signatures-and-proposals).

### Compatibility check

The server compares types, units of measurement, ranges, lengths and required fields.

- An error shows the field path. The `$` sign refers to the whole value.
- If only some output values fit the input, read the warning and choose `Confirm creation` only if that restriction works for you.

For example, the output might produce −40 to 100 °C while the input accepts 0 to 50 °C. With conditional compatibility, 25 °C passes and −10 °C does not.

For incompatible types, choose another pair or change the declarations in the [manifest](/developer/files/struct-unit-yml).

## External link

Both instances need version 1.7, federation enabled and [mutual trust](/user/network#instance-federation).

Open `Links` → `Create link` → `External`. Under `On another instance`, choose the remote end.

- **Input**. Select your local output. Find a trusted instance by address or fingerprint, then select the recipient's Unit and input. You can propose a link to another account owner.
- **Output**. Select your own remote output and your own local input. The remote instance needs an address and an existing session for the same key.

If you have no session there, make that instance your favorite, wait for sign-in and switch back. Choosing the output in the form leaves your favorite unchanged.

If an instance is missing, refresh the federation summary and check the trust status. If the fingerprint changed, contact the instance owner and wait until the new key is verified before signing.

## Signatures and proposals

The output owner signs first. Forwarding starts once the input owner has reviewed and signed the contract.

### For the output owner

1. As the output owner, choose `Review proposal`. Check both instances, the owner fingerprints and the Unit and topic IDs in the contract.
2. Verify the recipient's fingerprint with them directly. You can [copy your fingerprint from your profile](/user/account#overview).
3. Select `Sign and send`. While the status is `Awaiting signature`, the link does not forward data.

### For the input owner

1. As the input owner, switch to the receiving instance. Choose `Open links` in the [notification](/user/alerts) or select `Links` → `Filters` → `Proposals`.
2. Choose `Review and accept`. Verify the direction and both ends of the contract, then select `Sign and accept`. Decline any proposal you do not recognize.
3. Select `Refresh`. Once the link is `Active`, send a safe new test value from the device and check it at the input.

If you own both Units on different instances, complete both signing steps yourself.

## Checking and removing links

Search the list by device name. Under `Filters`, choose `All`, `Internal`, `External` or `Proposals`.

- If you only see IDs, select `Show device and topic`.
- You can open `Contract` for a signed link.

- **Inactive**. Check that federation is enabled and the peer is still trusted. For an active link with no messages, check device connectivity, output publication and the input schema.

### Resending if one side lacks confirmation

Once communication resumes, use `Resend` when available. The output owner resends a pending proposal and the input owner resends a signed contract.

This action does not replay old readings.

### Removing a link

1. Choose `Decline` for an incoming proposal or `Delete` for an outgoing proposal or a link.
2. Confirm the action.

Receiving the old contract again cannot restore the deleted link. To connect the pair again, create a new link.

A link permits forwarding. The owners keep control over their devices and data.

In 1.6, open existing links on the input or output card. See [topic links](/user/unit/io#links).
