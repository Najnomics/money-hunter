# Full Lido scope — campaign scope and rules

**Never submit.** Read-only research on the Immunefi **Lido** bug bounty (full program, not only Lido Lend).
Bytecode of **deployed mainnet contracts** is the object under test; source is read only to understand it.

## Program facts (Immunefi program page, captured 2026-12-06)

| Field | Value |
|---|---|
| Program | Lido (https://immunefi.com/program/lido/) — max bounty $2,000,000 |
| Last updated | 05 December 2026 |
| PoC | required for all severities |
| KYC | not required |
| Payouts | USDC/USDS/DAI/USDT on Ethereum, denominated in USD, by Lido contributors |
| Reward calc (SC) | Critical = 10% of funds directly affected, capped $2,000,000 |
| Track record | 43 reports, > $395,000 paid (docs, as of 2026-08-19) |
| Responsible publication | Category 3: approval required |

### Rewards by threat level

| Level | Smart contract | Web / app |
|---|---|---|
| Critical | $50,000 – $2,000,000 | $50,000 – $100,000 |
| High | $10,000 – $250,000 | $5,000 – $50,000 |
| Medium | $1,000 – $50,000 | $500 – $5,000 |
| Low | $50 – $1,000 | $50 – $500 |

SC breakdown: Critical loss of user funds needs ≥ $2M at risk; loss of non-user funds ≥ $1M. High needs ≥ $250k at risk. Medium needs ≥ $50k at risk.

## Assets in scope

### Smart contracts — 30 assets (12 read from program page 1; 18 on page 2 NOT machine-readable)

The program page is client-rendered; only page 1 of the asset list could be read. Working scope below is
page 1 **plus every repository linked from the official deployment page** (docs v4.1.0,
`reference/deployed-contracts-v4.1.0.txt`). **OPEN GAP:** confirm against page 2 of the program page.

| # | Asset (page 1) | Added |
|---|---|---|
| 1 | https://github.com/lidofinance/oz-merkle-tree | 2025-06-02 |
| 2 | https://github.com/lidofinance/validator-ejector | 2025-06-02 |
| 3 | https://github.com/lidofinance/lido-keys-api | 2025-06-02 |
| 4 | https://github.com/lidofinance/lido-oracle | 2025-06-02 |
| 5 | https://github.com/lidofinance/lido-council-daemon | 2025-06-02 |
| 6 | https://github.com/lidofinance/aragon-apps | 2025-06-02 |
| 7 | https://github.com/lidofinance/dual-governance | 2025-06-02 |
| 8 | https://github.com/lidofinance/lido-vesting-escrow | 2025-06-02 |
| 9 | https://github.com/lidofinance/stonks | 2025-06-02 |
| 10 | https://github.com/lidofinance/easy-track | 2025-06-02 |
| 11 | https://github.com/lidofinance/community-staking-module | 2025-06-02 |
| 12 | https://github.com/lidofinance/circuit-breaker | 2025-06-02 |

Repositories the deployment page links to (treated as in scope until page 2 is confirmed):
`lido-dao`, `accounting-oracle`, `withdrawal-queue-erc721`, `validator-triggerable-withdrawals`,
`stvaults`, `lend`, `lend-irm`, `lend-markets`, `lend-guardian-daemon` (the four `lend*` repos were
audited in the previous campaign, passes 1–13, 0 crit/high — reused, not redone).

### Web & app — 11 assets

| Asset | Type | Added |
|---|---|---|
| https://cm.lido.fi | Auxiliary | 2026-12-05 |
| http://stvaults.lido.fi/ | | 2026-03-26 |
| http://dao.lido.fi/ | | 2026-03-26 |
| https://trp.lido.fi | Auxiliary | 2025-06-02 |
| https://docs.lido.fi | Auxiliary | 2025-06-02 |
| https://blog.lido.fi | Auxiliary | 2025-06-02 |
| https://operators.lido.fi | Auxiliary | 2025-06-02 |
| https://lido.fi | | 2025-06-02 |
| https://csm.lido.fi | | 2025-06-02 |
| https://stake.lido.fi | | 2025-06-02 |
| https://github.com/lidofinance/onchain-mon | Auxiliary | 2025-06-02 |

## Impacts in scope (31 total; page 1 only — 20 read, 11 on page 2 NOT machine-readable)

### Smart contracts

Critical: Direct theft of any user funds, whether at-rest or in-motion, other than unclaimed yield ·
Permanent freezing of funds · Protocol insolvency · Any governance voting result manipulation.

High: Theft of tokenized staking yield · Permanent freezing of tokenized staking yield · Acquiring
owner/admin rights or roles without contract's owner/admin action · Missing access controls /
unprotected internal interfaces · Economic/financial attacks · Reversible freezing of funds ·
Off-chain apps sensitive data extraction (e.g. Oracle private keys) · Theft or loss of funds from a
treasury.

### Web & app

Critical: Execute arbitrary system commands · Taking and/or modifying authenticated actions on behalf
of other users without any interaction by that user · Subdomain takeover with already-connected wallet
interaction · Direct theft of user funds · Malicious interactions with an already-connected wallet
(modifying transaction arguments, substituting contract addresses, submitting malicious transactions).

High: Changing sensitive details of other users (incl. browser local storage) without connected wallet
and with up to one click · Subdomain takeover without already-connected wallet interaction · Retrieve
sensitive data/files from a running server (shadow, DB passwords, blockchain keys).

Medium: Open redirect · Injecting/modifying static content without JavaScript (HTML injection,
replacing text, arbitrary file uploads) · Improperly disclosing confidential user information.

Low: Changing details of other users (incl. local storage) without connected wallet and with significant
user interaction (iframing leading to modifying backend/browser state, with PoC).

## Out of scope (program)

- Best practice critiques; testnet-labelled contracts; reports on repo HEAD rather than deployed
  contracts; develop/feature branches rather than releases.
- Reports on off-chain components listed under Smart Contracts (e.g. Oracles) must describe the impact
  on the protocol itself and use the corresponding impact classification.
- Reports of re-entrancy attacks must be described in terms of impact on the protocol itself.
- Domains not listed; partner contracts (discretionary); auxiliary services only for full application
  takeover (e.g. execute arbitrary system commands).
- Default SC: incorrect data supplied by third-party oracles (does **not** exclude oracle manipulation /
  flash-loan attacks); impacts requiring basic economic and governance attacks (e.g. 51%); lack of
  liquidity; Sybil attacks; centralization risks.
- Default all: impacts requiring attacks the reporter already exploited; attacks requiring leaked
  keys/credentials; attacks requiring privileged addresses **without additional modifications to the
  privileges attributed**; depeg of an external stablecoin not caused by a code bug; secrets in GitHub
  without proof of production use; best-practice recommendations; feature requests; test/config files;
  phishing/social engineering.
- Default web: theoretical impacts without demonstration; physical access; local-network attacks;
  reflected plain-text injection (does not exclude reflected/persistent HTML injection); self-XSS;
  captcha bypass without impact; CSRF with no state-changing impact; missing security headers/cookie
  flags without demonstration; non-confidential server info disclosure (IPs, server names, stack
  traces); user/tenant enumeration; impacts needing unprompted in-app user actions; SSL/TLS best
  practices; DDoS-only; UI/UX; browser/plugin defects; leakage of non-sensitive API keys; CSP bypass
  requiring browser bugs; SPF/DMARC; automated scanner reports without demonstrated impact; non-future-proof
  NFT rendering.

## Known issues (not reportable)

- Easy Track motion snapshot block is `block.number` at creation; LDO flash-loan objection from many
  accounts can reach the objection threshold (https://github.com/lidofinance/easy-track/issues/26).

## Prohibited activities (program) — hard rules for this campaign

- **No testing on mainnet or public testnet deployed code.** All testing on local forks only.
- **No automated testing that generates significant traffic.**
- **No testing with pricing oracles or third-party smart contracts.**
- No DoS against project assets; no testing through third-party systems (browser extensions, SSO,
  ad networks); no phishing or social engineering of contributors/stakers.
- Immunefi rules (https://immunefi.com/rules/).

## Feasibility rules

- If the vulnerable contract can be paused: only the initial **1-hour** attack window counts.
- If it can only be upgraded: **5 days** for Critical, **9 days** for other issues.
- Reward needs: ≥ $2M user funds at risk (Critical), ≥ $250k (High), ≥ $50k (Medium).

## Campaign rules (standing, from the operator)

- Never submit. Never print secrets. Neutral wording.
- Fork of deployed contracts only; transactions only (no state overrides on protocol contracts).
- Funds-at-risk calculation for every surviving lead; attack window stated.
- Small commands (`head -40`, timeout 300). Commit and push after each step to `cursor/lido-full-audit`.
- No skills of any kind (no apex skills, no harness pipeline). The 8-method methodology only
  ([TEMPLATE.md](TEMPLATE.md)).
