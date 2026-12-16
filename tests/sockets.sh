#!/bin/bash
set -euo pipefail

php_source_dir="${PHP_SOURCE_DIR:-/usr/src/php}"
tests_dir="${php_source_dir}/ext/sockets/tests"

# bug63000.phpt joins a multicast group, which fails with ENODEV without a
# route (the sandbox has only loopback). Skip as the other multicast tests do.
test_file="${tests_dir}/bug63000.phpt"
if [[ -f "${test_file}" ]] && ! grep -q -- '--SKIPIF--' "${test_file}"; then
  sed -i '/^--FILE--$/i\
--SKIPIF--\
<?php\
$s = socket_create(AF_INET, SOCK_DGRAM, SOL_UDP);\
if (@socket_set_option($s, IPPROTO_IP, MCAST_JOIN_GROUP, ["group" => "224.0.0.251", "interface" => 0]) === false\
    && socket_last_error($s) === SOCKET_ENODEV) {\
    die("skip no route for multicast (ENODEV)");\
}\
?>' "${test_file}"
fi

# These skip only for non-root. With the host's network (the flatpak-builder
# action's run-tests) root in the sandbox may not create raw sockets. The
# socket_*recvfrom_afpacket* tests are new in PHP 8.6. The check goes at the
# end of SKIPIF, which a --CONFLICTS-- section may follow.
for spec in "socket_icmp.phpt|AF_INET, SOCK_RAW, IPPROTO_ICMP" "socket_afpacket.phpt|AF_PACKET, SOCK_RAW, ETH_P_IP" \
    "socket_recvfrom_afpacket_no_port.phpt|AF_PACKET, SOCK_RAW, ETH_P_ALL" \
    "socket_sendto_recvfrom_afpacket.phpt|AF_PACKET, SOCK_RAW, ETH_P_ALL" \
    "socket_sendto_recvfrom_afpacket_errors.phpt|AF_PACKET, SOCK_RAW, ETH_P_ALL" \
    "socket_sendto_recvfrom_afpacket_malformed.phpt|AF_PACKET, SOCK_RAW, ETH_P_ALL"; do
  test_file="${tests_dir}/${spec%%|*}"
  if [[ -f "${test_file}" ]] && ! grep -q 'cannot create raw sockets' "${test_file}"; then
    awk -v check="<?php if (@socket_create(${spec#*|}) === false) die('skip cannot create raw sockets'); ?>" '
      skipif && /^--[A-Z_]+--$/ { print check; skipif = 0 }
      { print }
      /^--SKIPIF--$/ { skipif = 1 }
    ' "${test_file}" > "${test_file}.tmp"
    mv "${test_file}.tmp" "${test_file}"
    grep -q 'cannot create raw sockets' "${test_file}"
  fi
done
