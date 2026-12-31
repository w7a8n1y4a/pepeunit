# Using an Ethereum wallet with Pepeunit

Open a terminal in a private directory. Both commands use [Cast](https://www.getfoundry.sh/cast/wallet-operations).

## Create a wallet

```bash
cast wallet new . wallet.json
```

Choose a password. Cast saves the encrypted file `wallet.json` in the current directory and prints your public `Address`. Back up the file and keep the password separately. Never share either.

## Sign the message

Under `Account → Balance`, select `Link wallet` or `Change wallet`, paste the new address and select `Request message to sign`. Check the instance domain, account and address. You have five minutes to confirm.

```bash
cast wallet sign --keystore ./wallet.json "$(cat)"
```

Run the command in the same directory. While the terminal waits, select `Copy message` in Pepeunit. Paste all eight lines into the terminal, press `Enter`, then press `Ctrl+D` on an empty line. Enter your password. Paste the entire output line including `0x` into `Wallet signature` and confirm the link.

## Instance address

Owners only need the [first command](#create-a-wallet) in a separate directory. In `Limits and billing`, paste the public `Address` into `Instance address on Ethereum Mainnet` and save the settings. Receiving ETH requires no signature.
