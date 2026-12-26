# Checks IPv4 plans before anything exists. IPAM does the same job on AWS, but
# only for pools it manages, and it costs money per active address.

locals {
  all = merge(
    { for k, c in var.networks : "network/${k}" => c },
    { for k, c in var.reserved : "reserved/${k}" => c },
    { for i, c in var.supernets : "supernet/${i}" => c },
  )

  # First and last address of each range as numbers.
  range = {
    for k, c in local.all : k => {
      first = sum([for i, o in split(".", split("/", c)[0]) : tonumber(o) * pow(256, 3 - i)])
      last  = sum([for i, o in split(".", split("/", c)[0]) : tonumber(o) * pow(256, 3 - i)]) + pow(2, 32 - tonumber(split("/", c)[1])) - 1
    }
  }

  names = sort(keys(var.networks))

  overlaps = flatten([
    for i, a in local.names : [
      for b in slice(local.names, i + 1, length(local.names)) : "${a} (${var.networks[a]}) overlaps ${b} (${var.networks[b]})"
      if local.range["network/${a}"].first <= local.range["network/${b}"].last && local.range["network/${b}"].first <= local.range["network/${a}"].last
    ]
  ])

  reserved_hits = flatten([
    for a in local.names : [
      for r in sort(keys(var.reserved)) : "${a} (${var.networks[a]}) uses reserved range ${r} (${var.reserved[r]})"
      if local.range["network/${a}"].first <= local.range["reserved/${r}"].last && local.range["reserved/${r}"].first <= local.range["network/${a}"].last
    ]
  ])

  outside = [
    for a in local.names : "${a} (${var.networks[a]}) is outside every supernet"
    if !anytrue([
      for i, s in var.supernets :
      local.range["network/${a}"].first >= local.range["supernet/${i}"].first && local.range["network/${a}"].last <= local.range["supernet/${i}"].last
    ])
  ]

  problems = concat(local.overlaps, local.reserved_hits, local.outside)
}
