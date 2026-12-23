locals {
  node_cloud_init_common = {
    lab_track              = var.lab_track
    enable_cluster_compute = tostring(local.enable_cluster_compute)
    mn_ip                  = "10.0.101.11"
    ha_ip_public           = "10.0.102.10"
    ha_ip_private          = "10.0.101.10"
    password_root          = var.vis-password_root
    password_admin         = var.vis-password_admin
    cluster_name           = local.cluster_name
    cluster_node_count     = local.mn_count + local.worker_node_count
  }
}

## VIS node instances: main (MN) nodes come first, then workers.
## With 3 main nodes and 1 worker: node1-node3 are main nodes, node4 is a worker.
resource "openstack_compute_instance_v2" "vis-nodes" {
  count = local.mn_count + local.worker_node_count
  name  = "node${count.index + 1}.lab"
  flavor_id = (
    count.index < local.mn_count
    ? data.openstack_compute_flavor_v2.vis-flavor_main.id
    : data.openstack_compute_flavor_v2.vis-flavor_worker[0].id
  )
  key_pair = openstack_compute_keypair_v2.ssh_key.name
  block_device {
    uuid                  = local.vis-image_id
    volume_type           = var.vis-storage_policy
    source_type           = "image"
    volume_size           = 150
    boot_index            = 0
    destination_type      = "volume"
    delete_on_termination = true
  }

  block_device {
    volume_type           = var.vis-storage_policy
    source_type           = "blank"
    destination_type      = "volume"
    volume_size           = 100
    boot_index            = 1
    delete_on_termination = true
  }

  block_device {
    volume_type           = var.vis-storage_policy
    source_type           = "blank"
    destination_type      = "volume"
    volume_size           = 100
    boot_index            = 2
    delete_on_termination = true
  }

  network {
    uuid        = openstack_networking_network_v2.lab-storage_net.id
    fixed_ip_v4 = "10.0.100.1${count.index + 1}"
  }
  network {
    uuid        = openstack_networking_network_v2.lab-private_net.id
    fixed_ip_v4 = "10.0.101.1${count.index + 1}"
  }
  network {
    uuid        = openstack_networking_network_v2.lab-public_net.id
    fixed_ip_v4 = "10.0.102.1${count.index + 1}"
  }
  dynamic "network" {
    for_each = local.enable_cluster_compute ? [1] : []
    content {
      uuid        = openstack_networking_network_v2.lab-vm_public_net[0].id
      fixed_ip_v4 = "10.44.0.1${count.index + 1}"
    }
  }
  config_drive = true
  user_data = join("\n", [
    local.cloud_init_lab_log,
    templatefile(local.node_cloud_init_template,
      merge(
        local.node_cloud_init_common,
        {
          storage_ip   = "10.0.100.1${count.index + 1}"
          private_ip   = "10.0.101.1${count.index + 1}"
          public_ip    = "10.0.102.1${count.index + 1}"
          hostname     = "node${count.index + 1}.lab"
          vm_public_ip = local.enable_cluster_compute ? "10.44.0.1${count.index + 1}" : ""
        }
      )
    )
  ])

  # Fixed IP addresses need the subnets, and the network IDs alone do not make Terraform wait for them.
  depends_on = [
    openstack_networking_subnet_v2.lab-storage_net-subnet,
    openstack_networking_subnet_v2.lab-private_net-subnet,
    openstack_networking_subnet_v2.lab-public_net-subnet,
    openstack_networking_subnet_v2.lab-vm_public_net-subnet,
  ]
}
