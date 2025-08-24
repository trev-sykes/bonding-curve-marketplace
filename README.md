# ETH-Backed Bonding Curve Marketplace — Foundry + React

A **full-stack decentralized application (dApp)** that allows users to create, mint, and trade **ERC-6909 shareable tokens** backed by ETH. Each token operates with its own **quadratic bonding curve**, forming a **self-contained economy** with transparent ETH reserves, creator incentives, and protocol fees.

This architecture enables **on-chain price discovery**, automated fee distribution, and seamless tokenized trading in a decentralized environment.

---

## 🧩 How It Works

1. **Token Creation**  
   - Users can deploy unique ERC-6909 tokens directly from the dApp.  
   - Each token is initialized with **metadata** (name, symbol, URI) and an empty ETH reserve.  
   - Tokens are uniquely identified by a `tokenId` and linked to the **creator's address**.  

2. **Quadratic Bonding Curve**  
   - Each token follows a **quadratic pricing formula** for minting and burning:  
     ```
     Price per token = BASE_PRICE + SLOPE × totalSupply
     ```  
   - As more tokens are minted, the price **increases non-linearly**, creating natural scarcity and incentivizing early participation.  
   - When tokens are burned, the bonding curve calculates the corresponding ETH refund, ensuring transparent reserves.

3. **Minting Tokens**  
   - Users send ETH to mint tokens.  
   - The contract calculates the **maximum number of tokens purchasable** based on the bonding curve and the ETH sent.  
   - Fees (creator + protocol) are automatically deducted, and the net ETH is added to the token's **reserve**.  
   - Excess ETH sent beyond the required amount is **refunded** automatically.

4. **Burning Tokens**  
   - Users can burn tokens to redeem ETH from the token's reserve.  
   - The contract calculates the **refund amount** based on the current supply and the bonding curve formula.  
   - Tokens are burned, and ETH is transferred back to the user while the reserve is updated.  

5. **Fee Distribution**  
   - A small **percentage fee (e.g., 1%)** is taken on every mint transaction.  
   - Fees are **split between the creator and the protocol**, incentivizing token creation and sustaining the platform.

6. **Self-Contained Economies**  
   - Each token maintains its own ETH reserve, creator fees, and protocol fees.  
   - This design allows each token to function as an **independent financial ecosystem** with full transparency and automated on-chain operations.

---

## ✨ Features

- **ERC-6909 tokens** — flexible, shareable token standard.  
- **Quadratic bonding curves** — dynamic price discovery for minting and burning.  
- **ETH reserves** — transparent collateralization for each token.  
- **Automated fees** — creator & protocol fees distributed on-chain.  
- **On-chain metadata** — name, symbol, and URI stored on-chain.  
- **Frontend dashboard** — mint, trade, and burn tokens via React.  
- **Real-time visualizations** — bonding curve charts and reserve data updated dynamically.

---

## 🛠 Tech Stack

### Smart Contracts (Backend)
- **Foundry** — smart contract development, testing, and deployment.  
- **Solidity** — ERC-6909 implementation and ETH-backed bonding curve logic.

### Frontend (App)
- **React + Vite** — modern frontend framework and tooling.  
- **wagmi + viem + ethers** — wallet integration and contract interactions.  
- **Zustand** — global state management.  
- **SWR + GraphQL** — live blockchain data fetching.  
- **nft.storage (IPFS)** — decentralized storage for token metadata.  
- **Lightweight-charts & Plotly.js** — bonding curve and reserve visualizations.  
- **Lucide, confetti, spinners** — polished UI/UX components.

---

## 📂 Project Structure
```text
hype_bonding-curve-marketplace/
├── contracts/        # Foundry smart contracts
│   ├── src/          # Solidity source files
│   ├── test/         # Unit tests
├── frontend/         # React frontend
│   ├── src/          # React components
│   ├── public/       # Static assets
│   └── .env          # Local environment variables 
```

---

## 📜 Contract Overview

The `ETHBackedTokenMinter` contract enables users to:

- Create ERC-6909 tokens with **custom metadata**.  
- Mint tokens with ETH using a **quadratic bonding curve**.  
- Burn tokens to redeem ETH from the token's **reserve**.  
- Automatically distribute **creator and protocol fees**.  
- Track and expose **token metadata, total supply, and reserves** for frontend integration.

The quadratic bonding curve ensures **fair price discovery** while maintaining **transparent reserves** and **automated economic incentives**.

## 🧮 Math / Contract Deep Dive

### Quadratic Bonding Curve
The price per token follows a quadratic formula:  

    Price per token = BASE_PRICE + SLOPE × totalSupply

- As supply increases, the price grows non-linearly.  
- Burning tokens refunds ETH based on the inverse of this curve.  

### Mint Calculation
- Calculates the **maximum tokens purchasable** for a given ETH input using the quadratic root formula.

Total cost is computed as the sum of an arithmetic series:  

    cost = amount * (BASE_PRICE + SLOPE * currentSupply) + (SLOPE * amount * (amount - 1)) / 2

- Fees (1%) are split between the **creator** and **protocol**.  
- Net ETH is added to the token’s reserve.  
- Any excess ETH is refunded to the user.  

### Burn Calculation
Refund formula:  

    refund = amount * BASE_PRICE + SLOPE * (amount * (supply - 1) - (amount * (amount - 1)) / 2)

- Ensures transparent reserves and prevents overdrawing ETH.  
- Tokens are burned, and the reserve is updated accordingly.  

### Security & Gas Optimizations
- `nonReentrant` modifier prevents reentrancy attacks.  
- `sqrt` function uses Babylonian method for efficient integer square roots.  
- `MAX_MINT_PER_TRANSACTION` prevents excessively large mints and high gas usage.  

### Token Metadata & Reserves
- Each token maintains:  
  - `name`, `symbol`, `uri`  
  - `totalSupply` and `reserve`  
  - `creator` address  
- Enables **self-contained, independent token economies** with on-chain transparency.
