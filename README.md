# 🏁 ReferRace

A **one-round referral competition** smart contract, paid in an ERC20 token (such as USDT) and built with **Foundry**.

Players join by depositing tokens under an existing member's referral. When the round ends, the member(s) with the **most referrals** win a prize for each referral, and everything else goes to the owner.

---

## ✨ Features

- 🔗 **Referral-only entry:** every new player must name an existing member as their referrer (the owner is the first member)
- 🏆 **Top referrers win:** all members tied for the most referrals get `20 tokens × referrals`
- ⏱ **Fixed-length round:** set at deployment; joining closes and paying out opens at the same moment
- 💵 **Works with real USDT:** uses OpenZeppelin `SafeERC20` and reads the token's decimals, so amounts are in whole tokens on any token
- 🔒 **Pays out once:** `reward()` can be called by anyone after the round, and only once
- 🧪 **21 Foundry tests:** unit tests, a USDT-style token and fuzz tests over random referral trees

---

## 🔄 How a round works

```
deploy(token, duration) ── owner is member #0
        │
        ▼
participate(referrer, amount ≥ 100)   ← anyone, once, until endTime
        │   deposit goes to the contract, referrer's count +1
        ▼
endTime reached
        │
        ▼
reward()   ← anyone, once
        ├─ each member with the top referral count gets 20 × referrals tokens
        └─ the rest of the balance goes to the owner
```

**Example:** Alice joins under the owner, then Bob, Carol and Dave join under Alice (100 tokens each, 400 in total). Alice has the most referrals (3), so she gets **60 tokens**, and the owner gets the remaining **340**.

---

## 🛠 Functions

| Function | Who | Description |
|---|---|---|
| `participate(referralId, amount)` | anyone, once | Join under `referralId` with `amount` whole tokens (min 100). Approve `amount × 10^decimals` first. |
| `reward()` | anyone, after `endTime` | Pays the top referrer(s), sends the rest to the owner. Only once. |
| `getReferralCount(user)` / `isMember(user)` | view | A member's referral count / membership. |
| `getUser(i)` / `getUsersCount()` | view | Members in join order (index 0 is the owner). |
| `getWinners()` / `isRewarded()` | view | Winners after payout / whether payout happened. |
| `startTime()` / `endTime()` / `token()` | view | Round settings. |

---

## 🚀 Getting started

Install [Foundry](https://book.getfoundry.sh/getting-started/installation), then:

```bash
git clone --recurse-submodules https://github.com/Elmirataghinasab/ReferRace.git
cd ReferRace
forge build
forge test
```

### 📦 Deploy

```bash
# Local: deploys a test token (MUSDT) and a 1-day round
anvil
forge script script/Deploy.s.sol --rpc-url http://127.0.0.1:8545 --private-key <ANVIL_KEY> --broadcast

# Real network: use an existing token and a custom round length (seconds)
TOKEN_ADDRESS=<usdt_address> ROUND_DURATION=604800 \
forge script script/Deploy.s.sol --rpc-url <RPC_URL> --account <keystore_name> --broadcast
```

---

## 📝 Notes

- **The owner is a member too.** They can win the prize like anyone else, and also receive whatever is left after the prizes.
- **Prizes come from deposits.** Every referral brings in at least 100 tokens and the prize is 20 per referral, so the pot always covers the prizes.
- **Gas:** `reward()` loops over all members, so it's meant for small and medium rounds.

## 📄 License

MIT

## ✨ Author

Built by [Elmira Taghinasab](https://github.com/Elmirataghinasab).
