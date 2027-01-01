# Contributing to IdentityTokens-EVM-Contracts

## Before coding

1. Search existing issues. If needed, open one describing the problem, expected behavior, and technical approach.
2. Ask to be assigned and wait for maintainer approval before starting. Discuss major changes with maintainers on [Discord](https://discord.gg/eqYhuFzuKN), including storage and security implications.
3. Fork the repository on GitHub, then clone your fork: `git clone https://github.com/YOUR-USERNAME/IdentityTokens-EVM-Contracts.git`.
4. In the cloned repository, add the original repository as a remote: `git remote add upstream https://github.com/StabilityNexus/IdentityTokens-EVM-Contracts.git`.
5. Follow [SETUP.md](SETUP.md) to install dependencies, build, test, and deploy. Create a focused branch from the current base.

## Make the change

- Keep each PR focused and linked to its issue. Add or update Forge tests for contract changes; check access control, edge cases, and gas impact.
- Use `make test`, `make fmt-check`, and `make lint` before requesting review. For intentional gas changes, follow the [gas snapshot instructions](README.md#gas-snapshot-checks).
- Review the complete diff and explain ABI, storage, gas, security, deployment, and frontend effects. Update frontend integration when a contract function, event, or error changes.
- Open a PR with the issue link, summary, and commands run. Address review feedback and CI failures.
