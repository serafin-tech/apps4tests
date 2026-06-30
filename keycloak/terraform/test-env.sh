#!/bin/bash
# Test environment variables for Terraform
export TF_VAR_keycloak_url="http://localhost:8080"
export TF_VAR_keycloak_client_id="admin-cli"
export TF_VAR_keycloak_client_secret="admin"  # Using admin user credential for now
export TF_VAR_oidc_client_secret="FXv2ugPyXsF2hN46EoAL3bmvx5MiUdHf"
