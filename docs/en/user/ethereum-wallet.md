# Using an Ethereum wallet with Pepeunit

Open a terminal in a private directory. Use [Cast](https://www.getfoundry.sh/cast/wallet-operations) to manage the wallet.

## Create a wallet

If you need a new password for Cast, this Python 3 command prints 40 random characters in your terminal. Save the password in a password manager.

```bash
python3 -I -c 'import secrets; print(secrets.token_urlsafe(30))'
```

Create the wallet and enter the password when Cast prompts you.

```bash
cast wallet new . wallet.json
```

Cast saves the encrypted file `wallet.json` in the current directory and prints your public `Address`. Back up the file and keep the password separately. Never share either.

## Find your wallet address

Run this command in the directory containing `wallet.json` and enter your password. Cast prints your public address starting with `0x`.

```bash
cast wallet address --keystore ./wallet.json
```

## Sign the message

Under `Account → Wallet → Manage`, select `Link wallet` or `Change wallet`, paste the new address and select `Request message to sign`. Check the instance domain, account and address. You have five minutes to confirm.

```bash
cast wallet sign --keystore ./wallet.json "$(cat)"
```

Run the command in the same directory. While the terminal waits, select `Copy message` in Pepeunit. Paste all eight lines into the terminal, press `Enter`, then press `Ctrl+D` on an empty line. Enter your password. Paste the entire output line including `0x` into `Wallet signature` and confirm the link.

## Send ETH

Run the command from the directory containing `wallet.json`. Replace `0x...` with the recipient’s full address and `0.001` with the amount in ETH. Keep the `ether` suffix. To fund Pepeunit, send from your linked wallet to the address under `Wallet → Manage → Deposit`.

**Once you enter the password, Cast sends real ETH on Ethereum Mainnet.** Check the address and amount before running the command. Leave enough ETH for the [network fee](https://ethereum.org/en/developers/docs/gas/).

```bash
cast send 0x... --value 0.001ether --keystore ./wallet.json \
  --chain 1 --rpc-url https://ethereum-rpc.publicnode.com
```

This example uses a public [PublicNode](https://ethereum.publicnode.com/) endpoint. You can substitute your own Mainnet RPC URL. Save the `transactionHash` to check the transfer on [Etherscan](https://etherscan.io/).

## Instance address

Owners only need to [create a wallet](#create-a-wallet) in a separate directory. Open `Monetization → Wallet`, paste the public `Address` into `Instance address` and select `Save`. Use the pencil icon to change the saved address. Receiving ETH requires no signature.
