#!/usr/bin/env python3
"""
Create the two AgentCore Identity OAuth credential providers this demo needs:
  * M2M (client credentials) -> used by the CI/CD 2LO target
  * GitHub 3LO (authorization code) -> used by the GitHub target

Adapted (trimmed to M2M + GitHub) from the AWS sample:
  agentcore-samples/01-features/05-authenticate-and-authorize/03-m2m-3lo/setup_oauth_providers.py
If you prefer, run that script instead — this is the lightweight self-contained variant.

Reads from environment (source ../config.env first):
  AWS_REGION, M2M_POOL_ID, M2M_CLIENT_ID, M2M_CLIENT_SECRET
  GITHUB_CLIENT_ID, GITHUB_CLIENT_SECRET
Optional provider names (defaults shown):
  M2M_PROVIDER_NAME=cicd-m2m-provider
  GITHUB_PROVIDER_NAME=github-3lo-provider

Prints the provider names to put in config.env, and the GitHub callback URL you
must add to your GitHub OAuth App.
"""

import os
import sys

from bedrock_agentcore.services.identity import IdentityClient

REGION = os.environ["AWS_REGION"]
M2M_POOL_ID = os.environ["M2M_POOL_ID"]
M2M_CLIENT_ID = os.environ["M2M_CLIENT_ID"]
M2M_CLIENT_SECRET = os.environ["M2M_CLIENT_SECRET"]
GITHUB_CLIENT_ID = os.environ.get("GITHUB_CLIENT_ID", "")
GITHUB_CLIENT_SECRET = os.environ.get("GITHUB_CLIENT_SECRET", "")

M2M_PROVIDER_NAME = os.environ.get("M2M_PROVIDER_NAME", "cicd-m2m-provider")
GITHUB_PROVIDER_NAME = os.environ.get("GITHUB_PROVIDER_NAME", "github-3lo-provider")

identity = IdentityClient(region=REGION)


def create_m2m():
    discovery = f"https://cognito-idp.{REGION}.amazonaws.com/{M2M_POOL_ID}/.well-known/openid-configuration"
    print(f"Creating M2M provider '{M2M_PROVIDER_NAME}'...")
    try:
        identity.create_oauth2_credential_provider({
            "name": M2M_PROVIDER_NAME,
            "credentialProviderVendor": "CustomOauth2",
            "oauth2ProviderConfigInput": {
                "customOauth2ProviderConfig": {
                    "clientId": M2M_CLIENT_ID,
                    "clientSecret": M2M_CLIENT_SECRET,
                    "oauthDiscovery": {"discoveryUrl": discovery},
                }
            },
        })
        print(f"  created: {M2M_PROVIDER_NAME}")
    except Exception as e:  # noqa: BLE001
        if "already exists" in str(e).lower():
            print(f"  {M2M_PROVIDER_NAME} already exists.")
        else:
            raise


def create_github():
    if not (GITHUB_CLIENT_ID and GITHUB_CLIENT_SECRET):
        print("Skipping GitHub provider (GITHUB_CLIENT_ID / GITHUB_CLIENT_SECRET not set).")
        return
    print(f"Creating GitHub 3LO provider '{GITHUB_PROVIDER_NAME}'...")
    try:
        provider = identity.create_oauth2_credential_provider({
            "name": GITHUB_PROVIDER_NAME,
            "credentialProviderVendor": "GithubOauth2",
            "oauth2ProviderConfigInput": {
                "githubOauth2ProviderConfig": {
                    "clientId": GITHUB_CLIENT_ID,
                    "clientSecret": GITHUB_CLIENT_SECRET,
                }
            },
        })
        callback = provider.get("callbackUrl", "")
    except Exception as e:  # noqa: BLE001
        if "already exists" in str(e).lower():
            print(f"  {GITHUB_PROVIDER_NAME} already exists.")
            existing = identity.cp_client.get_oauth2_credential_provider(name=GITHUB_PROVIDER_NAME)
            callback = existing.get("callbackUrl", "")
        else:
            raise
    print(f"  created: {GITHUB_PROVIDER_NAME}")
    if callback:
        print("\n  ADD THIS CALLBACK URL to your GitHub OAuth App (Authorization callback URL):")
        print(f"    {callback}")


if __name__ == "__main__":
    create_m2m()
    print()
    create_github()
    print("\n================ ADD THESE TO config.env ================")
    print(f"export M2M_PROVIDER_NAME={M2M_PROVIDER_NAME}")
    print(f"export GITHUB_PROVIDER_NAME={GITHUB_PROVIDER_NAME}")
    print("=========================================================")
