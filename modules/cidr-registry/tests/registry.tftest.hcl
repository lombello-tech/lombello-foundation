variables {
  supernets = ["10.0.0.0/8"]
}

run "accepts_adjacent_networks" {
  command = plan
  variables {
    networks = { prod = "10.0.0.0/16", nonprod = "10.1.0.0/16", small = "10.2.0.0/22", next = "10.2.4.0/22" }
  }
  assert {
    condition     = length(output.networks) == 4
    error_message = "Adjacent networks do not overlap."
  }
}

run "rejects_equal_networks" {
  command = plan
  variables {
    networks = { prod = "10.0.0.0/16", nonprod = "10.0.0.0/16" }
  }
  expect_failures = [output.networks]
}

run "rejects_nested_networks" {
  command = plan
  variables {
    networks = { prod = "10.0.0.0/16", nonprod = "10.0.128.0/20" }
  }
  expect_failures = [output.networks]
}

run "rejects_network_outside_the_supernet" {
  command = plan
  variables {
    networks = { legacy = "192.168.0.0/16" }
  }
  expect_failures = [output.networks]
}

run "rejects_the_cloudflare_device_range" {
  command = plan
  variables {
    supernets = ["100.64.0.0/10"]
    networks  = { overlay = "100.100.0.0/16" }
  }
  expect_failures = [output.networks]
}

run "rejects_host_bits" {
  command = plan
  variables {
    networks = { typo = "10.0.1.0/16" }
  }
  expect_failures = [var.networks]
}
