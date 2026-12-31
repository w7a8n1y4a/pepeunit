# Links

A link forwards new messages from one Unit's output to another Unit's input. For example, a sensor publishes temperature on `temperature` and a controller expects a number in °C on `room_temperature`.

Both devices keep using their own [topics](/user/unit/io). The server forwards the messages.

| Where the endpoints are | What to do in 1.7 and 1.8 |
| --- | --- |
| You own both Units on one instance | Create an internal link |
| Another user owns the input on the same instance | Sign a proposal and wait for the input owner to sign |
| The Units are on different instances | Check mutual trust and sign at both ends, even if you own both Units |

On an instance with billing enabled, each owner accounts for their end of a link. For example, one successful local message between two of your Units counts twice, once at the output and once at the input. Across instances, each event has a weight of 2. In the [cost calculator](/user/account#cost-calculator), enter each instance’s counts before doubling.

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

Both instances need version 1.7 or 1.8, federation enabled and [mutual trust](/user/network#instance-federation).

To propose a link, you only need a session on the instance that hosts your Unit. Federation lets you find another owner’s input or output. A remote instance without a public address needs a working route through a gateway.

Open `Links` → `Create link` → `External`. Under `On another instance`, choose the remote end.

| On another instance | On the current instance | Example |
| --- | --- | --- |
| `Input` | Choose your output | You offer to send readings from your sensor to someone else’s controller |
| `Output` | Choose your input | You request readings from someone else’s sensor for your controller |

In the remote topic column, find the trusted instance by address or fingerprint. Select the Unit and its topic. Your favorite instance stays the same.

If an instance is missing, refresh the federation summary and check the trust status. If the fingerprint changed, contact the instance owner and wait until the new key is verified before signing.

## Signatures and proposals

The person proposing the link signs first. The other owner approves it on the instance that hosts their Unit. Readings always flow from output to input.

### Sending a proposal

1. Select `Review proposal`. Check the proposer, both instance and owner fingerprints, and the Unit and topic IDs.
2. Verify the other owner’s fingerprint with them directly. You can [copy your fingerprint from your profile](/user/account#overview).
3. Select `Sign and send`. While the status is `Awaiting signature`, the link does not forward data.

### Accepting a proposal

1. On your Unit’s instance, choose `Open links` in the [notification](/user/alerts) or select `Links` → `Filters` → `Proposals`.
2. Choose `Review and accept`. Check the proposer, the direction and both endpoints of the contract. Decline any proposal you do not recognize.
3. Select `Sign and accept`. The client verifies the proposer’s signature and key fingerprint, then signs the same contract with your key.

If you own both Units on different instances, switch to the other instance and approve the proposal there with the same key.

### For the output owner

On a single instance, you always propose the link to the other owner. For an external link, the input owner can also send you a request. Before accepting it, check what data your Unit will share.

Select `Refresh`. Once the link is `Active`, send a safe new test value from the output.

### For the input owner

On a single instance, wait for the output owner’s proposal. For an external link, you can request data yourself. After activation, check that the input receives the test value from the intended output in the expected units.

## Checking and removing links

Search the list by device name. Under `Filters`, choose `All`, `Internal`, `External` or `Proposals`.

- If you only see IDs, select `Show device and topic`.
- You can open `Contract` for a signed link.
- **Inactive**. Check that federation is enabled and the peer is still trusted. For an active link with no messages, check device connectivity, output publication and the input schema.
- For an active link, also check [UnitIO availability](/user/account#if-unitio-processing-pauses) at both ends. An input stops receiving messages when its owner runs out of spendable funds or daily allowance.

### Resending if one side lacks confirmation

Once the instances reconnect, use `Resend`. Button availability depends on the link status and who signed first.

- `Pending` — the proposer resends the proposal.
- `Active` — the owner who accepted the proposal resends the signed contract.

This action does not replay old readings.

### Removing a link

1. Choose `Decline` for an incoming proposal or `Delete` for an outgoing proposal or a link.
2. Confirm the action.

Receiving the old contract again cannot restore the deleted link. To connect the pair again, create a new link.

A link permits forwarding. The owners keep control over their devices and data.

In 1.6, open existing links on the input or output card. See [topic links](/user/unit/io#links).
