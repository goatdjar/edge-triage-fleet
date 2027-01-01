# infra/modules/regional-hub/tests/hub_contract.tftest.hcl

mock_provider "aws" {}

variables {
  name_prefix = "edge-triage-fleet-dev"
  environment = "dev"
  region      = "us-east-1"
  kms_key_arn = "arn:aws:kms:<region>:<account-id>:key/<kms-key-id>"
}

run "hub_contract_is_derived_from_inputs" {
  command = plan

  assert {
    condition     = output.hub_contract.name_prefix == "edge-triage-fleet-dev"
    error_message = "hub_contract.name_prefix should match the configured name_prefix."
  }

  assert {
    condition     = output.hub_contract.environment == "dev"
    error_message = "hub_contract.environment should match the configured environment."
  }

  assert {
    condition     = output.hub_contract.region == "us-east-1"
    error_message = "hub_contract.region should match the configured region."
  }

  assert {
    condition     = output.hub_contract.queue_name_hint == "edge-triage-fleet-dev-us-east-1-escalations"
    error_message = "queue_name_hint should derive from name_prefix and region."
  }

  assert {
    condition     = output.hub_contract.artifact_prefix == "edge-triage-fleet-dev/us-east-1/artifacts/"
    error_message = "artifact_prefix should derive from name_prefix and region."
  }

  assert {
    condition     = output.hub_contract.log_group_hint == "/aws/edge-triage-fleet/edge-triage-fleet-dev/us-east-1/hub"
    error_message = "log_group_hint should derive from name_prefix and region."
  }

  assert {
    condition     = output.hub_contract.topology == "single-region-m3"
    error_message = "hub_contract.topology should be single-region-m3."
  }

  assert {
    condition     = output.kms_key_arn == "arn:aws:kms:<region>:<account-id>:key/<kms-key-id>"
    error_message = "kms_key_arn output should pass through the configured key ARN."
  }
}

run "rejects_invalid_name_prefix" {
  command = plan

  variables {
    name_prefix = "INVALID!"
  }

  expect_failures = [var.name_prefix]
}

run "rejects_invalid_environment" {
  command = plan

  variables {
    environment = "DEV"
  }

  expect_failures = [var.environment]
}

run "rejects_invalid_region" {
  command = plan

  variables {
    region = "us_east_1"
  }

  expect_failures = [var.region]
}

run "rejects_invalid_kms_key_arn" {
  command = plan

  variables {
    kms_key_arn = "not-a-kms-key-arn"
  }

  expect_failures = [var.kms_key_arn]
}

run "rejects_invalid_escalation_queue_retention" {
  command = plan

  variables {
    escalation_queue_retention_seconds = 30
  }

  expect_failures = [var.escalation_queue_retention_seconds]
}

run "rejects_invalid_log_retention" {
  command = plan

  variables {
    log_retention_days = 2
  }

  expect_failures = [var.log_retention_days]
}
