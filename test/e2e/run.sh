#!/usr/bin/env bash
# End-to-end test: deploys to a fresh Anvil node and runs one user journey with real transactions.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.."

PORT=8545 # fixed by make deploy-anvil
RPC="http://127.0.0.1:$PORT"
MNEMONIC="test test test test test test test test test test test junk" # Anvil's public default
BROADCAST=broadcast/Deploy.s.sol/31337/run-latest.json
THIRTY_DAYS=2592000

anvil_pid=""
log=""

# Helpers

step() { echo "- $*"; }

fail() {
    echo "FAIL: $*" >&2
    exit 1
}

# No exit here, so the script keeps its original exit code.
cleanup() {
    if [[ -n "$anvil_pid" ]]; then
        kill "$anvil_pid" 2>/dev/null || true
        wait "$anvil_pid" 2>/dev/null || true
    fi
    if [[ -n "$log" ]]; then rm -f "$log"; fi
}

# assert_eq <what> <expected> <actual>
assert_eq() {
    [[ "$2" == "$3" ]] || fail "$1"$'\n'"  expected: $2"$'\n'"  actual:   $3"
}

# send <private key> <contract> <signature> [args] [--value wei]; prints the receipt
send() {
    local key=$1 receipt
    shift
    receipt=$(cast send --rpc-url "$RPC" --private-key "$key" --json "$@") || fail "cast send $*"
    assert_eq "receipt status of $2" 0x1 "$(jq -r .status <<<"$receipt")"
    echo "$receipt"
}

# call <contract> <signature> [args]; strips the "[1.23e2]" hint cast adds to large numbers
call() {
    cast call --rpc-url "$RPC" "$@" | sed -E 's/ \[[0-9.]+e[0-9]+\]//g'
}

# expect_revert <error signature> <private key> <contract> <signature> [args]
expect_revert() {
    local selector output key=$2 want=$1
    selector=$(cast sig "$want")
    shift 2
    if output=$(cast send --rpc-url "$RPC" --private-key "$key" "$@" 2>&1); then
        fail "$2"$'\n'"  expected: revert $want"$'\n'"  actual:   success"
    fi
    # The quotes make this match the whole revert data, not just its start.
    [[ "$output" == *"data: \"$selector\""* ]] ||
        fail "$2"$'\n'"  expected: revert $want ($selector)"$'\n'"  actual:   $output"
}

# minted_id <receipt>; reads the token id from the ERC721 Transfer event
minted_id() {
    local id
    id=$(jq -er --arg t "$TRANSFER_TOPIC" '.logs[] | select(.topics[0] == $t) | .topics[3]' <<<"$1") ||
        fail "no Transfer event in the receipt"
    cast to-dec "$id"
}

# deployed <contract name>; prints its address, and fails unless it was created exactly once
deployed() {
    local address
    address=$(jq -er --arg n "$1" '
        [.transactions[] | select(.transactionType == "CREATE" and .contractName == $n) | .contractAddress]
        | if length == 1 then .[0] else error("expected 1 CREATE of \($n), got \(length)") end' "$BROADCAST") ||
        fail "could not read the $1 address from $BROADCAST"
    cast to-check-sum-address "$address"
}

key() { cast wallet private-key "$MNEMONIC" "$1"; }
address() { cast wallet address --private-key "$1"; }
balance() { cast balance --rpc-url "$RPC" "$1"; }

# Start Anvil

for tool in forge cast anvil jq make; do
    command -v "$tool" >/dev/null || fail "$tool is required but not installed"
done

if (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; then
    fail "port $PORT is already in use; stop that process and try again"
fi

trap cleanup EXIT
log=$(mktemp)

step "start Anvil"
# 5 ETH instead of 10000 keeps wei balances within bash's 64-bit integers.
anvil --host 127.0.0.1 --port "$PORT" --chain-id 31337 --balance 5 >"$log" 2>&1 &
anvil_pid=$!

deadline=$((SECONDS + 30))
until cast chain-id --rpc-url "$RPC" >/dev/null 2>&1; do
    kill -0 "$anvil_pid" 2>/dev/null || fail "Anvil exited early: $(cat "$log")"
    ((SECONDS < deadline)) || fail "Anvil did not answer within 30 seconds"
    sleep 0.2
done
# If another node took the port first, ours has exited and the answer came from that one.
kill -0 "$anvil_pid" 2>/dev/null || fail "Anvil exited early: $(cat "$log")"

# Deploy

step "deploy"
rm -f "$BROADCAST" # never read addresses from an earlier run
make deploy-anvil || fail "make deploy-anvil"
[[ -f "$BROADCAST" ]] || fail "deploy did not write $BROADCAST"

IDENTITY=$(deployed IdentitySystem)
PROFILE=$(deployed ProfileSystem)
for contract in "$IDENTITY" "$PROFILE"; do
    code=$(cast code --rpc-url "$RPC" "$contract")
    [[ "$code" != 0x ]] || fail "no code at $contract"
done
assert_eq "profileSystem()" "$PROFILE" "$(call "$IDENTITY" "profileSystem()(address)")"

DEV_KEY=$(key 1)
RECEIVER=$(address "$(key 2)")
A_KEY=$(key 3)
B_KEY=$(key 4)
A=$(address "$A_KEY")
B=$(address "$B_KEY")
TRANSFER_TOPIC=$(cast sig-event "Transfer(address,address,uint256)")

# Journey. The --value amounts are donations, checked in step 11.

step "1. A and B create roots"
receipt=$(send "$A_KEY" "$IDENTITY" "createRootIdentity(string)" Alice --value 1000)
a_root=$(minted_id "$receipt")
receipt=$(send "$B_KEY" "$IDENTITY" "createRootIdentity(string)" Bob)
b_root=$(minted_id "$receipt")
assert_eq "owner of A's root" "$A" "$(call "$IDENTITY" "ownerOf(uint256)(address)" "$a_root")"
assert_eq "owner of B's root" "$B" "$(call "$IDENTITY" "ownerOf(uint256)(address)" "$b_root")"

step "2. A creates a profile"
METADATA="(string,string,string,string,string,string,string,string,string,string)"
receipt=$(send "$A_KEY" "$PROFILE" "createProfile($METADATA,(uint32,string,string)[])" \
    '("Alice","alice_1","","","","","","","","")' "[]" --value 2000)
profile=$(minted_id "$receipt")
assert_eq "getProfile" '("Alice", "alice_1", "", "", "", "", "", "", "", "")' \
    "$(call "$PROFILE" "getProfile(uint256)($METADATA)" "$profile")"

step "3. A creates a token"
receipt=$(send "$A_KEY" "$IDENTITY" "createToken(string,string,bytes,string,uint256)" GitHub social 0x1234 "" 0)
token=$(minted_id "$receipt")
assert_eq "getWalletTokens of A" "[$profile, $token]" \
    "$(call "$IDENTITY" "getWalletTokens(address)(uint256[])" "$A")"

step "4. B attests the token"
send "$B_KEY" "$IDENTITY" "attestToken(uint256,uint256)" "$token" 86400 --value 3000 >/dev/null
assert_eq "active attestations" 1 "$(call "$IDENTITY" "getActiveAttestationCount(uint256)(uint256)" "$token")"

step "5. B revokes the attestation"
send "$B_KEY" "$IDENTITY" "revokeAttestation(uint256)" "$token" >/dev/null
assert_eq "active attestations" 0 "$(call "$IDENTITY" "getActiveAttestationCount(uint256)(uint256)" "$token")"

step "6. B flags too early"
expect_revert "RootTooNew()" "$B_KEY" "$IDENTITY" "flagToken(uint256)" "$token"

step "7. B flags after 30 days"
cast rpc --rpc-url "$RPC" evm_increaseTime "$THIRTY_DAYS" >/dev/null
cast rpc --rpc-url "$RPC" evm_mine >/dev/null
send "$B_KEY" "$IDENTITY" "flagToken(uint256)" "$token" >/dev/null
# cast prints one struct field per line; flagCount is the 12th field of DataTypes.Token.
TOKEN_FIELDS="uint256,uint256,string,string,bytes,string,uint256,uint256,uint256,uint256,bool,uint256,uint256"
assert_eq "flagCount" 1 "$(call "$IDENTITY" "tokens(uint256)($TOKEN_FIELDS)" "$token" | sed -n 12p)"

step "8. A offers the profile to B"
send "$A_KEY" "$IDENTITY" "transferToken(uint256,address)" "$profile" "$B" >/dev/null
assert_eq "profile owner" "$A" "$(call "$IDENTITY" "ownerOf(uint256)(address)" "$profile")"

step "9. B accepts the profile"
send "$B_KEY" "$IDENTITY" "acceptProfileTransfer(uint256)" "$profile" >/dev/null
assert_eq "profile owner" "$B" "$(call "$IDENTITY" "ownerOf(uint256)(address)" "$profile")"
assert_eq "hasProfile of A" false "$(call "$IDENTITY" "hasProfile(address)(bool)" "$A")"
assert_eq "hasProfile of B" true "$(call "$IDENTITY" "hasProfile(address)(bool)" "$B")"

step "10. B burns the profile"
send "$B_KEY" "$IDENTITY" "burnToken(uint256)" "$profile" >/dev/null
assert_eq "hasProfile of B" false "$(call "$IDENTITY" "hasProfile(address)(bool)" "$B")"
assert_eq "usernameTaken" false "$(call "$PROFILE" "usernameTaken(string)(bool)" alice_1)"

step "11. dev withdraws the donations"
assert_eq "IdentitySystem balance" 4000 "$(balance "$IDENTITY")" # steps 1 and 4
assert_eq "ProfileSystem balance" 2000 "$(balance "$PROFILE")"   # step 2
before=$(balance "$RECEIVER")
send "$DEV_KEY" "$IDENTITY" "withdrawDevFees()" >/dev/null
assert_eq "IdentitySystem balance" 0 "$(balance "$IDENTITY")"
assert_eq "ProfileSystem balance" 0 "$(balance "$PROFILE")"
assert_eq "receiver balance" "$((before + 6000))" "$(balance "$RECEIVER")"

echo "PASS: all end-to-end steps passed"
