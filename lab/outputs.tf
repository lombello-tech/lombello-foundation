output "billable" {
  description = "How many of each charged item this configuration creates, by the names of costs/prices.json."
  value = {
    tgw_attachment_hour = length(module.attachment)
    ipam_enabled        = var.ipam
    t4g_nano_hour       = length(aws_instance.probe)
    gp3_gb_month        = sum(concat([0], [for i in aws_instance.probe : i.root_block_device[0].volume_size]))
    nat_gateway_hour    = length([for s in module.spoke : s if s.profile.nat_gateway])
  }
}

output "expected" {
  description = "What each probe should report."
  value = {
    for name in keys(local.networks) : name => merge(
      { for other in keys(local.networks) : "to-${other}" => contains(module.attachment[name].visible_to, other) ? "open" : "closed" if other != name },
      { egress-ipv6 = "open", egress-ipv4 = "closed", imdsv1 = "closed" },
    )
  }
}

output "probe_instances" {
  description = "Instance of each probe, for aws ec2 get-console-output."
  value       = { for k, i in aws_instance.probe : k => i.id }
}

output "attachments" {
  description = "State of each attachment."
  value       = { for k, a in module.attachment : k => a.state }
}
