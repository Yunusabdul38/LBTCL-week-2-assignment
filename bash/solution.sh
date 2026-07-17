# Get blockchain info using bitcoin-cli
blockchain_info=$(bitcoin-cli getblockchaininfo)

# Print the blockchain info
echo "$blockchain_info"

# Create/Load the wallets, named 'Miner' and 'Trader'. Have logic to optionally create/load them if they do not exist or not loaded already.
for w in Miner Trader; do
  bitcoin-cli -regtest createwallet "$w" 2>/dev/null || bitcoin-cli -regtest loadwallet "$w" 2>/dev/null || true
done

# Generate spendable balances in the Miner wallet. How many blocks needs to be mined?
# Generate spendable balances in the Miner wallet. How many blocks needs to be mined?
# we mine 101 blocks directly to the miner address/wallet.
# The block reward from the first block becomes spendable once it has
# 100 confirmations, which is why 101 blocks are generated.
MINER_ADDRESS=$(bitcoin-cli -regtest -rpcwallet=Miner getnewaddress "Mining Reward")
bitcoin-cli -regtest generatetoaddress 103 "$MINER_ADDRESS" > /dev/null 2>&1
echo "Mined 101 blocks to Miner address"

# Load Trader wallet and generate a new address
TRADER_ADDRESS=$(bitcoin-cli -regtest -rpcwallet=Trader getnewaddress "Received")

# Create parent transaction in the Miner wallet, sending 70 BTC to the Trader wallet address
# Remember to signal for RBF
MINER_CHANGE_ADDRESS=$(bitcoin-cli -regtest -rpcwallet=Miner getnewaddress "Change")
UNSPENT=$(bitcoin-cli -regtest -rpcwallet=Miner listunspent)
TXID_0=$(echo "$UNSPENT" | jq -r '.[0].txid')
VOUT_0=$(echo "$UNSPENT" | jq -r '.[0].vout')
TXID_1=$(echo "$UNSPENT" | jq -r '.[1].txid')
VOUT_1=$(echo "$UNSPENT" | jq -r '.[1].vout')
RAW_TX=$(bitcoin-cli -regtest createrawtransaction "[{\"txid\":\"$TXID_0\",\"vout\":$VOUT_0,\"sequence\":4294967293},{\"txid\":\"$TXID_1\",\"vout\":$VOUT_1}]" "[{\"$TRADER_ADDRESS\":70},{\"$MINER_CHANGE_ADDRESS\":29.99999}]")

# Sign and broadcast the transaction
SIGNED_TX_JSON=$(bitcoin-cli -regtest -rpcwallet=Miner signrawtransactionwithwallet "$RAW_TX")
SIGNED_TX_HEX=$(echo "$SIGNED_TX_JSON" | jq -r '.hex')
TXID=$(bitcoin-cli -regtest sendrawtransaction "$SIGNED_TX_HEX")
echo "Transaction ID: $TXID"

# Output the parent transaction in the specified format to parent.json
TX_JSON=$(bitcoin-cli -regtest getrawtransaction "$TXID" true)
MEMPOOL_JSON=$(bitcoin-cli -regtest getmempoolentry "$TXID")
jq -n --argjson tx "$TX_JSON" --argjson mp "$MEMPOOL_JSON" '{txid: $tx.txid, input: [$tx.vin[] | {txid: .txid, vout: .vout}], output: [$tx.vout[] | {scriptpubkey: .scriptPubKey.hex, amount: .value}], fee: $mp.fees.base, weight: $tx.weight}' > parent.json

# Create and child transaction that spends the parent transaction output
CHILD_INPUT_VOUT=$(echo "$TX_JSON" | jq '.vout[] | select(.value == 29.99999) | .n')
MINER_CHILD_ADDRESS=$(bitcoin-cli -regtest -rpcwallet=Miner getnewaddress "Child Receive")
CHILD_RAW_TX=$(bitcoin-cli -regtest createrawtransaction "[{\"txid\":\"$TXID\",\"vout\":$CHILD_INPUT_VOUT}]" "[{\"$MINER_CHILD_ADDRESS\":29.99998}]")
CHILD_SIGNED_JSON=$(bitcoin-cli -regtest -rpcwallet=Miner signrawtransactionwithwallet "$CHILD_RAW_TX")
CHILD_SIGNED_HEX=$(echo "$CHILD_SIGNED_JSON" | jq -r '.hex')
CHILD_TXID=$(bitcoin-cli -regtest sendrawtransaction "$CHILD_SIGNED_HEX")
echo "Child Transaction ID: $CHILD_TXID"

# Output the child transaction in the specified format to child.json
CHILD_TX_JSON=$(bitcoin-cli -regtest getrawtransaction "$CHILD_TXID" true)
CHILD_MEMPOOL_JSON=$(bitcoin-cli -regtest getmempoolentry "$CHILD_TXID")
jq -n --argjson tx "$CHILD_TX_JSON" --argjson mp "$CHILD_MEMPOOL_JSON" '{txid: $tx.txid, input: [$tx.vin[] | {txid: .txid, vout: .vout}], output: [$tx.vout[] | {scriptpubkey: .scriptPubKey.hex, amount: .value}], fee: $mp.fees.base, weight: $tx.weight}' > child.json

# Fee bump the Parent transaction using RBF. Do not use bitcoin-cli bumpfee
RBF_RAW_TX=$(bitcoin-cli -regtest createrawtransaction "[{\"txid\":\"$TXID_0\",\"vout\":$VOUT_0,\"sequence\":4294967293},{\"txid\":\"$TXID_1\",\"vout\":$VOUT_1,\"sequence\":4294967293}]" "[{\"$TRADER_ADDRESS\":70},{\"$MINER_CHANGE_ADDRESS\":29.99989}]")

# Sign and broadcast the fee-bumped transaction
RBF_SIGNED_JSON=$(bitcoin-cli -regtest -rpcwallet=Miner signrawtransactionwithwallet "$RBF_RAW_TX")
RBF_SIGNED_HEX=$(echo "$RBF_SIGNED_JSON" | jq -r '.hex')
RBF_TXID=$(bitcoin-cli -regtest sendrawtransaction "$RBF_SIGNED_HEX")
echo "RBF Transaction ID: $RBF_TXID"

# Output the fee-bumped parent transaction in the specified format to parent-rbf.json
RBF_TX_JSON=$(bitcoin-cli -regtest getrawtransaction "$RBF_TXID" true)
RBF_MEMPOOL_JSON=$(bitcoin-cli -regtest getmempoolentry "$RBF_TXID")
jq -n --argjson tx "$RBF_TX_JSON" --argjson mp "$RBF_MEMPOOL_JSON" '{txid: $tx.txid, input: [$tx.vin[] | {txid: .txid, vout: .vout}], output: [$tx.vout[] | {scriptpubkey: .scriptPubKey.hex, amount: .value}], fee: $mp.fees.base, weight: $tx.weight}' > parent-rbf.json

