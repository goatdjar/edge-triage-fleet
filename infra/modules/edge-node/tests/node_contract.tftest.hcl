# infra/modules/edge-node/tests/node_contract.tftest.hcl

variables {
  name_prefix           = "edge-triage-fleet-dev"
  environment           = "dev"
  hub_region            = "us-east-1"
  escalation_queue_hint = "edge-triage-fleet-dev-us-east-1-escalations"
  artifact_prefix       = "edge-triage-fleet-dev/us-east-1/artifacts/"
  node_role_arn         = "arn:aws:iam::<account-id>:role/<edge-node-role-name>"
}

run "node_contract_is_derived_from_inputs" {
  command = plan

  assert {
    condition     = output.node_contract.name_prefix == "edge-triage-fleet-dev"
    error_message = "node_contract.name_prefix should match the configured name_prefix."
  }

  assert {
    condition     = output.node_contract.environment == "dev"
    error_message = "node_contract.environment should match the configured environment."
  }

  assert {
    condition     = output.node_contract.hub_region == "us-east-1"
    error_message = "node_contract.hub_region should match the configured hub_region."
  }

  assert {
    condition     = output.node_contract.node_id == "node-01"
    error_message = "node_contract.node_id should default to node-01."
  }

  assert {
    condition     = output.node_contract.escalation_queue_hint == "edge-triage-fleet-dev-us-east-1-escalations"
    error_message = "node_contract.escalation_queue_hint should match the regional-hub queue hint."
  }

  assert {
    condition     = output.node_contract.artifact_prefix == "edge-triage-fleet-dev/us-east-1/artifacts/"
    error_message = "node_contract.artifact_prefix should match the regional-hub artifact prefix."
  }

  assert {
    condition     = output.node_contract.heartbeat_interval_seconds == 30
    error_message = "node_contract.heartbeat_interval_seconds should default to 30."
  }

  assert {
    condition     = output.node_contract.mode == "m3-contract"
    error_message = "node_contract.mode should be m3-contract."
  }

  assert {
    condition     = output.node_role_arn == "arn:aws:iam::<account-id>:role/<edge-node-role-name>"
    error_message = "node_role_arn output should pass through the configured role ARN."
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

run "rejects_invalid_hub_region" {
  command = plan

  variables {
    hub_region = "us_east_1"
  }

  expect_failures = [var.hub_region]
}

run "rejects_invalid_node_id" {
  command = plan

  variables {
    node_id = "NODE_01"
  }

  expect_failures = [var.node_id]
}

run "rejects_invalid_escalation_queue_hint" {
  command = plan

  variables {
    escalation_queue_hint = "bad queue name"
  }

  expect_failures = [var.escalation_queue_hint]
}

run "rejects_invalid_artifact_prefix" {
  command = plan

  variables {
    artifact_prefix = "/leading-slash"
  }

  expect_failures = [var.artifact_prefix]
}

run "rejects_invalid_heartbeat_interval" {
  command = plan

  variables {
    heartbeat_interval_seconds = 0
  }

  expect_failures = [var.heartbeat_interval_seconds]
}

run "rejects_invalid_node_role_arn" {
  command = plan

  variables {
    node_role_arn = "not-an-arn"
  }

  expect_failures = [var.node_role_arn]
}
