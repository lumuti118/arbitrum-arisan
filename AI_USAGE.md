# AI usage

This baseline was built with an AI coding agent (Muse, by Meta) working for a
human operator, and saying so plainly is part of the submission.

- The human set the constraints and direction: $0 total, no up-front KYC, no
  mainnet, honest existing-project status, and the arisan/consórcio concept
  for São Paulo.
- The AI wrote the Solidity contract, the test suite, the demo page and this
  documentation, checked the Paxos USDG addresses on-chain, ran the tests and
  the Arbitrum Sepolia fork test, and produced the narrated demo video with
  text-to-speech.
- Claims in this repo are limited to things that were actually executed:
  test counts come from Foundry output, the USDG address was read from the
  live chain, and the missing deployment is reported as missing.
- No code was copied from another hackathon project. Standard patterns
  (commit-reveal, Fisher-Yates, reentrancy guard, checks-effects-interactions)
  are textbook techniques, implemented here from scratch.
