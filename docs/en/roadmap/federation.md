# Cross-instance links

Proposal for links between devices on different instances. In 1.6, [federation](/development-pepeunit/mechanics/federation) exchanges profiles and public repositories.

## Main tasks of Federation

1. Links between UnitIO on different instances for data delivery at QoS 1 or lower
1. Synchronization of public repositories in a shared registry
1. The ability for a user to download all of their data - to make a backup of their account

## UnitIO link between instances

A UnitIO link between instances, including between different users, is signed with the users' private keys on the users' side. Two signatures are needed.

1. The Unit owner on the first instance uses their private key to sign a request that identifies their UnitIO output and the destination UnitIO input on the second instance.
1. The owner of the unit on the second instance receives a notification from the other instance asking to sign the link. The notification already contains the signature made with the private key of the user who owns the unit on the first instance.
1. The link is enabled after the second signature. Until then, messages to this input are not accepted.
1. Both instances must have the initiator's accounts, for pair
1. The domain is verified through a separate https request

## Moderation of instances in the federation
1. Automatic ban (increment 1, 7, 30 days) of external UnitIO that exceed the limits between instances
1. An automatic system for breaking trust between instances by adding an instance to a blacklist
1. Manual disconnection of instances by the administrator using blacklists. For extreme cases

## MessageProcessor improvements

### External interaction

1. Everything works on the current table of external links + signatures
    - this table shows where to relay internal messages
    - this table shows which messages can be trusted from outside
1. The transport uses gRPC or an equivalent protocol
1. When sending mqtt -> gRPC, when receiving gRPC -> mqtt
1. Sets ttl and other message parameters to avoid loops and duplicates
1. Denies service when the limit of external messages is exceeded
1. Breaks trust between instances if there are many anomalous topics
1. Validates `unit.yml` when the link is created

- Secure and stable external communication

### Mechanism for signing a link between two UnitIO on different instances

- The user trusts both instances
- There are always two signatures. The second is placed on an already half-signed contract, which arrives as a notification
- One multi-account on different instances: the same account signs both times with its private key: the second time on the other instance.
- With two multi-accounts on different instances, the other Unit owner checks the fingerprint of the initiator's permanent public key and adds the second signature. The initiator's account must be present on both instances.
- revision number

| # | Stage | What happens | Keys |
|---|---|---|---|
| 1 | First signature | The initiator signs the contract: which output of which Unit writes to which input, the revision number. The link is still disabled | The initiator's permanent private key |
| 2 | Half-signed contract | A notification arrives at the second instance. It already contains the first signature. The same account signs a second time with its private key. Another account checks the fingerprint and signs with its own | Second signature: the same private key or the private key of the second owner |
| 3 | Enabling | The link is enabled only after the second signature. Before it, messages to this input are not accepted | Both signatures match the permanent public keys |
| 4 | Delivery | The sender's instance passes the body, the Unit uuid, the output and the input over gRPC to the domain from the link. The domain is verified by a separate https request | There is no signature at this step |
| 5 | Receiving | The receiver's instance puts the body into the input if the sender's domain is the one in the link, and both signatures on the contract match | The permanent public keys of the signers |

- A link can be revoked with a new revision number: again the first signature, then the half-signed contract and the second signature. Or by deleting the contract on your side.
- A deep refactor of the tables will be required for external instances to work correctly
