# Multi-service authentication with Amazon Bedrock AgentCore Gateway

A from-scratch, runnable walkthrough that stands up **one** AgentCore Gateway fronting **three**
targets, each using a **different** outbound auth type, driven from a coding agent (Kiro, Claude Code,
Cursor) through a single MCP endpoint.

> **Note:** This is sample code, for non-production usage. You should work with your security and legal
> teams to meet your organizational security, regulatory, and compliance requirements before deployment.

| Target | Outbound auth | Runtime inbound auth | Tools |
| --- | --- | --- | --- |
| `internal-iam-target` | IAM (gateway service role, SigV4) | IAM | `hello`, `whoami` |
| `cicd-2lo-target` | 2LO — OAuth2 client credentials (M2M) | CUSTOM_JWT (M2M Cognito) | `trigger_build`, `get_build_status` |
| `github-3lo-target` | 3LO — per-user OAuth (authorization code) | n/a (GitHub-hosted MCP) | `get_me`, `search_repositories`, ... |

The agent configures one gateway URL and calls tools; the gateway resolves the right credential per
target. The agent never handles a credential.

This walkthrough works in any AWS Region where Amazon Bedrock AgentCore is available. Set `AWS_REGION`
in `config.env` and every command uses it. AgentCore is not offered in all Regions — for the current
list see [Amazon Bedrock AgentCore supported Regions](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/agentcore-regions.html).

---

## Prerequisites

- **AWS CLI v2 ≥ 2.35** — older versions reject the IAM MCP target's `iamCredentialProvider` field
  (2.34 returns `SDK_UNKNOWN_MEMBER`). Check with `aws --version`.
- **Python 3.11+** and the **AgentCore CLI** (`agentcore`) for deploying the MCP runtimes.
- **The `bedrock-agentcore` Python package** for the credential-provider script in step 5
  (`pip install bedrock-agentcore`; it may already be present from the AgentCore CLI). A recent `boto3`
  is also required.
- **AWS credentials** for your account/region (include `AWS_SESSION_TOKEN` if they are temporary/STS).
- **An AWS Region where Amazon Bedrock AgentCore is available** — AgentCore is not in every Region, so
  pick a supported one and set it as `AWS_REGION`. See [AgentCore supported Regions](https://docs.aws.amazon.com/bedrock-agentcore/latest/devguide/agentcore-regions.html).
- A **GitHub OAuth App** (or GitHub App) for the 3LO target — reuse an existing one or create a new one.
- A coding agent (Kiro / Claude Code / Cursor) to run the final demo (optional; you can test with `curl`).

The identity running these setup scripts needs permissions to create and configure the demo resources:
`bedrock-agentcore` and `bedrock-agentcore-control` for the gateway and targets, `cognito-idp` for the
user pools and app clients, `iam` to create the gateway service role and attach its inline policies, and
`secretsmanager` for the OAuth credential providers. Scope these to the specific actions and resources
you use rather than attaching `AdministratorAccess`. The gateway's own runtime permissions are created by
`setup/05-trust-policy-and-iam.sh` (step 6), which grants only the `bedrock-agentcore` actions the gateway
needs.

---

## Identity setup: two options

The Cognito pools and the AgentCore Identity credential providers can be created either way:

- **Option A — reuse the AWS samples.** The official repo already scripts this:
  `agentcore-samples/01-features/05-authenticate-and-authorize/03-m2m-3lo/` has `setup_cognito.py`
  (Cognito pools) and `setup_oauth_providers.py` (M2M + GitHub credential providers). There is also a
  CloudFormation Cognito stack under
  `01-features/07-centralize-and-govern-your-ai-infrastructure/01-gateway/00-optional-setup/`.
- **Option B — the lightweight scripts in this folder** (`setup/00*`, `setup/06*`). Self-contained, one
  folder, no cross-repo dependency. This README uses Option B.

Either way, for the GitHub 3LO provider setup, consent, and session binding in depth, see the AWS blog
and sample:
- Blog: <https://aws.amazon.com/blogs/machine-learning/connecting-mcp-servers-to-amazon-bedrock-agentcore-gateway-using-authorization-code-flow/>
- Sample: `agentcore-samples/06-workshops/02-AgentCore-gateway/05-mcp-server-as-a-target/03-authorization-code-flow`

---

## Configuration

All scripts auto-load `config.env` from this folder, so you do not need to `source` it each time. Copy
the template and fill values as each step produces them:

```bash
cp config.env.example config.env
# edit config.env: set AWS_REGION and ACCOUNT_ID to start
```

> Set your Region once in `config.env` (`AWS_REGION`); the shell scripts read it automatically. The
> `agentcore configure --region ...` commands below take the Region as a flag (not from `config.env`),
> so pass the same Region there. All resources must live in one Region, and it must be one where
> AgentCore is available (see the Prerequisites link).

---

## Step-by-step

> **Ordering matters.** The M2M Cognito pool must exist **before** you deploy the CI/CD runtime, because
> that runtime is deployed with CUSTOM_JWT inbound auth pointing at the M2M pool.

### 1. Deploy the internal runtime (IAM target)

```bash
cd servers/internal-mcp-server
agentcore configure --entrypoint src/main.py --protocol MCP --region <your-region> --disable-memory
agentcore deploy
cd ../..   # back to the repo root for the setup/ scripts
```

Answer the prompts: agent name `internal_mcp_server` (letters/numbers/underscores only — no hyphens),
`requirements.txt`, Direct Code Deploy, Python 3.11, auto-create execution role and S3, request-header
allowlist? no.

> **OAuth authorizer? → `no`.** This is the single most common mistake. The internal runtime is reached
> via **IAM (SigV4)**, so it must be deployed with **no** OAuth authorizer. If you answer `yes` here, the
> runtime will expect a JWT and the IAM target will fail to sync with `Authorization error when sending
> message`. (Contrast with the CI/CD runtime in step 3, which *does* use an OAuth/JWT authorizer.) A
> target can't be edited in place, so recovering from a wrong answer means: redeploy this runtime with
> `OAuth? no` (it bumps to a new *version* of the same runtime — not a new runtime), then delete and
> re-add `internal-iam-target` (`./setup/03-add-internal-iam-target.sh`).

Save the runtime ARN into `config.env` as `INTERNAL_RUNTIME_ARN`.

### 2. Create the M2M Cognito pool (needed before the CI/CD runtime)

```bash
./setup/00b-create-m2m-cognito.sh
```

Creates the pool, a hosted domain (required for the token endpoint), a resource server exposing
`cicd-api/build`, and an app client **with a secret**. Copy the printed `M2M_POOL_ID`, `M2M_CLIENT_ID`,
`M2M_CLIENT_SECRET` into `config.env`.

### 3. Deploy the CI/CD runtime (2LO target) with CUSTOM_JWT (M2M) inbound

```bash
cd servers/cicd-mcp-server
agentcore configure --entrypoint src/main.py --protocol MCP --region <your-region> --disable-memory
agentcore deploy
cd ../..   # back to the repo root
```

Same prompts as step 1, **except OAuth authorizer? `yes`**, then:
- Discovery URL: `https://cognito-idp.<region>.amazonaws.com/<M2M_POOL_ID>/.well-known/openid-configuration`
- Allowed OAuth client IDs: `<M2M_CLIENT_ID>`
- Allowed audience: leave blank. Allowed scope: leave blank.

This is essential: the 2LO flow sends the runtime a machine-to-machine Bearer token, so the runtime must
validate it (CUSTOM_JWT against the M2M pool). If you deploy it with IAM instead, the 2LO target sync
fails. Save the runtime ARN as `CICD_RUNTIME_ARN`.

> **Checkpoint — you should now have exactly two runtimes.** Open the AgentCore console → **Agents**
> (runtimes are listed there; or run `aws bedrock-agentcore-control list-agent-runtimes --region "$AWS_REGION"
> --query 'agentRuntimes[].{name:agentRuntimeName,status:status,version:agentRuntimeVersion}' --output table`).
> You should see **`internal_mcp_server`** (IAM inbound) and **`cicd_mcp_server`** (JWT/M2M inbound), both
> `Ready`. That's the whole model: **two runtimes, one gateway, three targets** (GitHub is an external
> MCP server, not a runtime you deploy). Redeploying a runtime bumps its *version* — it does not create an
> additional runtime, so the count stays at two.

### 4. Create the inbound Cognito pool (gateway JWT auth)

```bash
./setup/00-create-inbound-cognito.sh
```

Creates a user pool + app client (headless `USER_PASSWORD_AUTH`) + a test user (`INBOUND_USER`, default
`demo`) with the password you set in `INBOUND_PASSWORD` (required; min 8 chars with upper, lower, number,
and symbol). Copy `POOL_ID` and `CLIENT_ID` into `config.env`. Verify a token can be fetched:

```bash
./setup/get-inbound-token.sh   # prints an eyJ... access token
```

### 5. Create the credential providers (M2M + GitHub)

Add your GitHub OAuth App credentials to `config.env` (`GITHUB_CLIENT_ID`, `GITHUB_CLIENT_SECRET`), then:

```bash
python3 ./setup/06-create-credential-providers.py
```

Creates `cicd-m2m-provider` and `github-3lo-provider`. It prints a **GitHub callback URL** — add it to
your GitHub OAuth App's Authorization callback URL (GitHub Apps allow multiple callbacks, so keep any
existing ones). Provider names default to `cicd-m2m-provider` / `github-3lo-provider`.

> **Use the right callback URL (common mistake).** The value you paste into the GitHub OAuth App's
> **Authorization callback URL** is the provider's URL that this script prints — it looks like
> `https://bedrock-agentcore.<region>.amazonaws.com/identities/oauth2/callback/<provider-uuid>`. It is
> **not** the `http://localhost:8080/callback` return URL that appears later in the 3LO target config
> (`setup/02-add-github-3lo-target.sh`). That `localhost` value is only where AgentCore sends the user's
> browser *after* it completes the OAuth exchange; GitHub must redirect to the `bedrock-agentcore ...
> /identities/oauth2/callback/...` URL. Pasting `localhost:8080` into GitHub is the usual reason the
> authorize step fails.

### 6. Create the gateway service role

```bash
# set GATEWAY_SERVICE_ROLE in config.env, e.g. AgentCoreGatewayRole-use2
./setup/05-trust-policy-and-iam.sh
```

Creates the role (idempotent), sets the trust policy for the `bedrock-agentcore` service principal scoped
to your account, and attaches the AgentCore + Secrets Manager permissions.

> The trust policy scopes the source ARN to `arn:aws:bedrock-agentcore:<region>:<account>:*` (region
> wildcard is fine). Token Vault uses `workload-identity-directory` source ARNs, so scope by service
> principal + account rather than a narrow gateway ARN. The `AgentCoreAccess` permissions are scoped to
> `bedrock-agentcore` resources in your account and Region; for production, narrow the actions to only
> those your gateway uses.

### 7. Create the gateway

```bash
./setup/01-create-gateway.sh
```

Creates the MCP gateway (`supportedVersions: ["2025-11-25"]`) with Cognito CUSTOM_JWT inbound auth. Copy
the returned gateway id into `config.env` as `GATEWAY_ID`.

### 8. Attach the three targets

```bash
./setup/03-add-internal-iam-target.sh    # IAM
./setup/04-add-cicd-2lo-target.sh        # 2LO (client credentials)
./setup/02-add-github-3lo-target.sh      # 3LO (per-user OAuth)
```

- The IAM target uses `GATEWAY_IAM_ROLE` with `credentialProvider.iamCredentialProvider.service =
  bedrock-agentcore` (the SigV4 signing service; matches the runtime invocation host). Bare
  `GATEWAY_IAM_ROLE` is rejected for MCP-server targets.
- The GitHub target uses implicit sync, so it shows **"Needs authorization"** on creation — the gateway
  needs an admin OAuth consent to fetch and cache GitHub's tool schema. In the AgentCore console, open
  **Resources → Gateways → multi-auth-gateway**, choose the GitHub target,
  and complete the GitHub consent so it reaches **Ready**. (The browser may end on a `localhost`
  "connection refused" page after consent — that is expected here, and the target still reaches **Ready**
  with its tools cached.) Alternative: **Method 2 — provide the tool schema upfront** at target creation
  to skip admin auth entirely; see the AWS sample.

Confirm all three are `Ready` (inline commands need the vars, so `source config.env` first):

```bash
source config.env
aws bedrock-agentcore-control list-gateway-targets \
  --gateway-id "$GATEWAY_ID" --region "$AWS_REGION" \
  --query 'items[].{name:name,status:status}' --output table
```

---

## Test the demo

### IAM + 2LO (no user consent needed)

```bash
./setup/smoke-test.sh
```

Runs `tools/list` and calls `hello` (IAM) and `trigger_build` (2LO). Expect "Hello, developer!" and a
build id.

### GitHub 3LO (per-user consent, once)

```bash
./setup/test-github-3lo.sh
```

Fetches one inbound token, calls `get_me` (which elicits an auth URL), prints the URL, waits for you to
consent in the browser, then binds with the **same** token and retries — returning your GitHub profile.

> **3LO token lesson:** use the **same** inbound token to initiate `get_me` **and** to complete the
> binding (`complete-resource-token-auth`), and bind promptly — sessions are short-lived. Using two
> different token instances (even for the same user) or waiting too long causes
> `AccessDeniedException: Invalid or expired session`.
>
> **Optional automatic listener:** if you would rather have a local web server auto-complete the binding
> when the browser redirects (instead of the manual step in `test-github-3lo.sh`), use AWS's
> `callback_server.py` from
> `agentcore-samples/06-workshops/02-AgentCore-gateway/05-mcp-server-as-a-target/03-authorization-code-flow/utils/`.
> Start it with the **same** inbound token that initiates `get_me` (in a Kiro flow, that is the
> `mcp.json` bearer).

### Recovering a stuck 3LO authorization

If `get_me` returns an authorization error instead of a result — for example after the stored token is
revoked, or a long gap leaves a stale cached token — reset that user's authorization:

```bash
./setup/reauth-and-bind-github.sh
```

It calls `get_me` with `forceAuthentication` to flush the cached token from the Token Vault, prints a
fresh authorization URL, waits for you to consent, then binds with the **same** token and retries, all in
one flow. The target must be `Ready` first; if it shows `Failed` or needs authorization, run
`synchronize-gateway-targets` (or re-authorize in the console) so its tools are cached before re-running.

### Run it from a coding agent (Kiro / Claude Code / Cursor)

To drive all three targets from an agent instead of `curl`, see [`kiro/README.md`](kiro/README.md): add
the gateway to your agent's MCP config, run `./kiro/update-mcp-token.sh` to write a fresh inbound token,
reload the agent, and prompt *"say hello to developer, trigger a build for my-app, and tell me my GitHub
username."*

---

## Cleanup

```bash
./setup/cleanup.sh   # lists targets; follow the printed delete commands
```

Delete the targets first, then the gateway (a gateway with attached targets cannot be deleted). Deleting
a target does **not** delete the underlying runtime — remove runtimes (`agentcore`), Cognito pools, the
gateway role, and credential providers separately if you no longer need them.

---

## Repository layout

```
config.env.example              # all variables, grouped by step
servers/
  internal-mcp-server/          # IAM target (hello, whoami)
  cicd-mcp-server/              # 2LO target (trigger_build, get_build_status)
setup/
  00-create-inbound-cognito.sh  # inbound Cognito pool (USER_PASSWORD_AUTH)
  00b-create-m2m-cognito.sh     # M2M Cognito pool (client credentials)
  01-create-gateway.sh          # create the gateway
  02-add-github-3lo-target.sh   # 3LO target
  03-add-internal-iam-target.sh # IAM target
  04-add-cicd-2lo-target.sh     # 2LO target
  05-trust-policy-and-iam.sh    # gateway service role
  06-create-credential-providers.py  # M2M + GitHub AgentCore Identity providers
  get-inbound-token.sh          # fetch the inbound Bearer token
  smoke-test.sh                 # tools/list + IAM + 2LO calls
  test-github-3lo.sh            # GitHub 3LO: get_me -> consent -> bind -> retry
  reauth-and-bind-github.sh     # recover a stuck 3LO token (forceAuthentication -> consent -> bind -> retry)
  bind_user_session.sh          # standalone per-user session bind
  cleanup.sh                    # teardown helper
kiro/
  mcp.json.example              # remote MCP server config template
  update-mcp-token.sh           # headless: fetch inbound token -> write into mcp.json
  kiro_token.py                 # mcp.json updater (backup + atomic write + upsert)
  README.md                     # connect a coding agent + refresh the token
```

---

## About this example

The focus here is AgentCore Gateway's ability to unify multiple outbound auth types behind one gateway —
IAM, two-legged OAuth, and three-legged OAuth — for a single coding agent. To keep the spotlight on that
pattern, the pieces around it are intentionally lightweight and easy to stand up.

## Generalizing the M2M (2LO) target

The custom CI/CD server here is one example of a machine-to-machine backend, but the same 2LO wiring
applies to any service the agent calls as itself rather than on behalf of a specific user. The runtime
validates a client-credentials token over `CUSTOM_JWT` inbound, and the gateway obtains that token
through an AgentCore Identity credential provider, no matter what the backend actually does. Real-world
backends that fit this service-attributed pattern include observability platforms (querying error rates
or latency after a deploy), incident and on-call systems such as PagerDuty or ServiceNow (opening or
acknowledging incidents), artifact registries (publishing or promoting builds), feature-flag services
(toggling a rollout), and ticketing systems driven by an automation service account. Backends that must
act as an individual user, such as commenting or approving as that developer, belong on the 3LO path
instead.
