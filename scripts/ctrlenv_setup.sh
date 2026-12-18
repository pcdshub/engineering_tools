#!/bin/bash
#
# Source this script to set shared environment variables and gain access to shell functions:
# 1. ctrlenv-pathmunge: adds the bin from a bundle, environment, or application to your path at a specific version
# 2. ctrlenv-activate: activates a released pixi environment in the current shell (useful for scripts)
# 3. ctrlenv-shell: activates a released pixi environment in an exitable subshell (useful for interactive use)
# 4. ctrlenv-versions: shows you which versions exist for an environment or application
# 5. ctrlenv-show-apps: shows which applications exist that can be added to the path with ctrlenv-pathmunge
# 6. ctrlenv-show-envs: shows which environments exist that can be activated with ctrlenv-activate
# 7. ctrlenv-what: shows what tools and importable libraries an application or environment provides

# Defaults are:
# - Always the latest release
# - If unspecified, the latest bundle release is assumed
# - ctrlenv-base is the default environment
#
# Example usage:
# First, source this script
# source ctrlenv_setup.sh
#
# Then, try one of:
#
# Put the latest released bundle bin on your path:
# ctrlenv-pathmunge
# or
# ctrlenv-pathmunge latest-released
#
# Put a specific released bundle bin on your path:
# ctrlenv-pathmunge 2026/05/26_00
#
# Put the default released environment bin on your path:
# ctrlenv-pathmunge ctrlenv-widgets
#
# Put a specific released environment bin at a specific version on your path
# ctrlenv-pathmunge ctrlenv-lucid/v0.1.2
#
# Put a latest version of an app on your path
# ctrlenv-pathmunge pytmc
#
# Put a specific version of an app on your path
# ctrlenv-pathmunge pytmc/v2.20.0
#
# Activate the default environment
# ctrlenv-activate
# or
# ctrlenv-activate ctrlenv-base
#
# Activate the latest version of a specific environment
# ctrlenv-activate ctrlenv-widgets
#
# Activate a specific version of a specific environment
# ctrlenv-activate ctrlenv-lucid/v0.1.2
#
# Any invocation of ctrlenv-activate also works with ctrlenv-shell
# ctrlenv-shell ctrlenv-widgets
#
# Show which versions exist for an environment or application
# ctrlenv-versions ctrlenv-widgets
# ctrlenv-versions pytmc
#
# Show all of the apps or envs and a readme summary:
# ctrlenv-show-apps
# ctrlenv-show-envs
#
# Show what ctrlenv-pathmunge and ctrlenv-activate do with no args
# ctrlenv-what
#
# Show what ctrlenv-pathmunge and ctrlenv-activate do for ctrlenv-widgets
# ctrlenv-what ctrlenv-widgets
#

# Local path settings
PYPS_SITE_TOP="${PYPS_SITE_TOP:-/cds/group/pcds/pyps}"
CTRLENV_BUNDLE_TOP="${CTRLENV_BUNDLE_TOP:-"${PYPS_SITE_TOP}"/bundles}"
CTRLENV_ENVS="${PYPS_SITE_TOP}"/pixi
CTRLENV_APPS="${PYPS_SITE_TOP}"/apps
EPICS_SETUP=/cds/group/pcds/setup
EPICS_PROD=/cds/group/pcds/epics
EPICS_DEV=/cds/group/pcds/epics-dev

# Use epics-dev for the pixi/uv caches to avoid filling up small home quotas
# Note: this results in great performance if you also build envs in epics-dev
export PIXI_CACHE_DIR=/cds/group/pcds/epics-dev/"${USER}"/pixi_cache
export PIXI_CACHE_NETFS_REDIRECT="always"
export UV_CACHE_DIR=/cds/group/pcds/epics-dev/"${USER}"/uv_cache

# Default settings for qt
# Avoid OpenGL-related crash for remote sessions
# TODO: investigate whether this should be skipped for local desktop cpu/gpu
export QT_XCB_GL_INTEGRATION=none

# Default settings for pydm
export PYDM_CONFIRM_QUIT=0
export PYDM_DEFAULT_PROTOCOL=ca
export PYDM_DESIGNER_ONLINE=1
# TODO: remove hard-coded default stylesheet once pcdswidgets vacuum widgets no longer need it
export PYDM_STYLESHEET="${EPICS_DEV}"/screens/pydm/vacuumscreens/styleSheet/masterStyleSheet.qss
export PYDM_STYLESHEET_INCLUDE_DEFAULT=1
export PYDM_DISPLAYS_PATH="${EPICS_PROD}"/screens/pydm:"${EPICS_DEV}"/screens/pydm

# Default settings for our apps
export HAPPI_CFG="${CTRLENV_APPS}/hutch-python/device_config/happi.cfg"

# Make sure we have pathmunge command
if ! command -v pathmunge >/dev/null 2>&1 ; then
    # Use site-local version if available
    if [ -f "${EPICS_SETUP}"/pathmunge.sh ]; then
        source "${EPICS_SETUP}"/pathmunge.sh
    else
        # Provide simplest version as a backup
        pathmunge () {
            case ":${PATH}:" in
                *:"$1":*)
                    ;;
                *)
                    PATH=$1:$PATH
            esac
        }
    fi
fi

# Pick a backup at command runtime if EPICS_HOST_ARCH is never set
_ctrlenv-arch() {
    if [ -z "${EPICS_HOST_ARCH}" ]; then
        local archstr
        archstr="$(uname -r)"
        if [[ "$archstr" == *"el9"* ]]; then
            echo rhel9-x86_64
        elif [[ "$archstr" == *"el7"* ]]; then
            echo rhel7-x86_64
        else
            echo unknown
        fi
    else
        echo "${EPICS_HOST_ARCH}"
    fi
}

# Workaround for epics-base installs in pixi env breaking central install
# We did something similar in pcds_conda, but put it in each env instead of centrally
# Without this, basic epics utilities break and EPICS_HOST_ARCH is set to
# standard values like linux-x86_64 instead of SLAC disambiguations like rhel9-x86_64,
# which interferes with _ctrlenv-arch and other things
_reset_to_central_epics() {
    local setup_script
    setup_script="${SETUP_SITE_TOP:=/cds/group/pcds/setup}"/epicsenv-cur.sh
    if [ -f "${setup_script}" ]; then
        source "${setup_script}"
        return 0
    else
        echo "Failed to reactivate central EPICS: cannot find ${setup_script}" >&2
        return 1
    fi
}

# Add a ctrlenv bin to your path
ctrlenv-pathmunge() {
    local target
    local arch
    if [ -z "$1" ]; then
        target=latest-released
    else
        target="$1"
    fi
    arch="$(_ctrlenv-arch)"
    for target_dir in "${CTRLENV_BUNDLE_TOP}" "${CTRLENV_ENVS}" "${CTRLENV_APPS}"; do
        if [ -d "${target_dir}/${target}" ]; then
            if [ -d "${target_dir}/${target}/bin/${arch}" ]; then
                pathmunge "${target_dir}/${target}/bin/${arch}"
                return 0
            elif [ -d "${target_dir}/${target}/latest-released/bin/${arch}" ]; then
                pathmunge "${target_dir}/${target}/latest-released/bin/${arch}"
                return 0
            else
                # Error state: let's try to be a little bit helpful
                echo "Found matching area ${target_dir}/${target} but missing ${arch}, version, or latest-released" >&2
                ctrlenv-versions "$1" >&2
                return 1
            fi
        fi
    done
    echo "No matching path or version found for ctrlenv-pathmunge $target" >&2
    return 1
}

# Activate a ctrlenv environment
ctrlenv-activate() {
    local target
    local arch
    local has_central_epics
    local did_source
    if [ -z "$1" ]; then
        target=ctrlenv-base
    else
        target="$1"
    fi
    arch="$(_ctrlenv-arch)"
    if command -v caget >/dev/null 2>&1; then
        has_central_epics=1
    else
        has_central_epics=0
    fi
    did_source=0
    if [ -d "${CTRLENV_ENVS}/${target}" ]; then
        if [ -f "${CTRLENV_ENVS}/${target}/src/${arch}/.pixi/ctrlenv_activate" ]; then
            source "${CTRLENV_ENVS}/${target}/src/${arch}/.pixi/ctrlenv_activate"
            did_source=1
        elif [ -f "${CTRLENV_ENVS}/${target}/latest-released/src/${arch}/.pixi/ctrlenv_activate" ]; then
            source "${CTRLENV_ENVS}/${target}/latest-released/src/${arch}/.pixi/ctrlenv_activate"
            did_source=1
        else
            # Error state: let's try to be a little bit helpful
            echo "Found matching env ${CTRLENV_ENVS}/${target} but missing ${arch}, version, or latest-released" >&2
            ctrlenv-versions "$1" >&2
            return 1
        fi
    fi
    if [ "${did_source}" -eq 1 ]; then
        if [ "${has_central_epics}" -eq 1 ]; then
            _reset_to_central_epics
            return $?
        fi
        return 0
    fi
    echo "No matching env found for ctrlenv-activate $target" >&2
    return 1
}

# Enter an exitable shell with an environment.
# Useful for exploring the pixi environments interactively.
# Simply "exit" to exit the shell and deactivate the env.
# Do not use this in a shell script- it will interrupt your script with a prompt.
# This is functionally similar to the "pixi shell" command, but doesn't require pixi on the path.
ctrlenv-shell() {
    $SHELL -ic "ctrlenv-activate $*; exec $SHELL -i"
}

# Show which versions exist
ctrlenv-versions() {
    local target
    if [ -z "$1" ]; then
        target=ctrlenv-base
    else
        target="$1"
    fi
    for target_dir in "${CTRLENV_ENVS}" "${CTRLENV_APPS}"; do
        if [ -d "${target_dir}/${target}" ]; then
            echo "Showing versions for ${target}, deployed at ${target_dir}/${target}" >&2
            _ctrlenv-format-versions "${target_dir}/${target}"
            return 0
        fi
    done
    echo "No matching env or app found for ctrlenv-versions ${target}" >&2
    return 1
}

# Show the versions newest to oldest and which is latest-released
_ctrlenv-format-versions() {
    python3 - "$1" <<'PY'
import sys
from pathlib import Path

links = []
versions = []
for subpath in Path(sys.argv[1]).iterdir():
    if subpath.is_symlink():
        links.append((subpath.name, subpath.resolve().name))
    else:
        versions.append((subpath.name.split("."), subpath.name))
for lk in sorted(links):
    print(f"{lk[0]} -> {lk[1]}")
for vr in sorted(versions, reverse=True):
    print(vr[1])
PY
}

# Show which apps exist and their README info
ctrlenv-show-apps() {
    _ctrlenv-show-with-docs "${CTRLENV_APPS}" "${1}"
}

# Show which environments exist and their README info
ctrlenv-show-envs() {
    _ctrlenv-show-with-docs "${CTRLENV_ENVS}" "${1}"
}

# Helper function, show-apps and show-envs are basically the same thing
_ctrlenv-show-with-docs() {
    local readme
    local firstline
    local fulldesc
    local table_text
    if [ -n "$2" ]; then
        less "${1}/${2}/latest-released/README.md"
        return 0
    fi
    table_text="Env Name\tDescription"
    for envpath in "${1}"/*; do
        readme="${envpath}"/latest-released/README.md
        if ! [ -f "${readme}" ]; then
            continue
        fi
        firstline="$(_ctrlenv-first-md-pg "${readme}")"
        fulldesc="$(basename "${envpath}")\t${firstline}"
        table_text="${table_text}\n${fulldesc}"
    done
    printf '%b\n' "${table_text}" | column -t -s $'\t' --table-truncate 2
}

# Get the first paragraph, which should be a nice summary
_ctrlenv-first-md-pg() {
    python3 - "$1" <<'PY'
import sys
pg_parts = []
with open(sys.argv[1], "r") as fd:
    for line in fd:
        this_line = line.strip()
        if not this_line or line[0] == "#":
            if pg_parts:
                break
            continue
        pg_parts.append(this_line)
print(" ".join(pg_parts))
PY
}

# Show what an app or env provides
ctrlenv-what() {
    local target
    local found_tools
    local env_contents
    if [ -z "$1" ]; then
        target=bundles
    else
        target="$1"
    fi
    if [ "${target}" == bundles ]; then
        # Special case: we want to see the bundle bin, then ctrlenv-base for the activate
        # No searching needed- just use the subfunctions.
        # Pass empty string to get just "ctrlenv-pathmunge" and "ctrlenv-activate" in output with no arg.
        _ctrlenv-show-tool-bin "${CTRLENV_BUNDLE_TOP}" ""
        _ctrlenv-show-env-contents "${CTRLENV_ENVS}/ctrlenv-base" ""
        return 0
    else
        for target_dir in "${CTRLENV_ENVS}" "${CTRLENV_APPS}"; do
            if [ -d "${target_dir}/${target}" ]; then
                _ctrlenv-show-tool-bin "${target_dir}/${target}" "${target}"
                # Only environment releases can be activated
                if [ "${target_dir}" == "${CTRLENV_ENVS}" ]; then
                    _ctrlenv-show-env-contents "${target_dir}/${target}" "${target}"
                else
                    echo "\"ctrlenv-activate ${target}\" cannot be used, as it is an app, not an env."
                fi
                return 0
            fi
        done
    fi
    echo "No matching env or app found for ctrlenv-what ${target}" >&2
    return 1
}

# Show what tools are available on ctrlenv-pathmunge for a release path
# If there's stuff in bin, it will be part of ctrlenv-pathmunge
_ctrlenv-show-tool-bin() {
    found_tools="$(ls -1 "${1}/latest-released/bin/$(_ctrlenv-arch)")"
    if [ -z "${found_tools}" ]; then
        echo "\"ctrlenv-pathmunge ${2}\" adds no tools to the PATH."
    else
        if [ -z "${2}" ]; then
            echo "\"ctrlenv-pathmunge\" adds the following tools to the PATH:"
        else
            echo "\"ctrlenv-pathmunge ${2}\" adds the following tools to the PATH:"
        fi
        echo "${found_tools}"
    fi
}

# Show what python libraries are available on ctrlenv-activate for a release path
# The pixi command to check the env is slow
# Rely on a file placed there ahead of time, since env doesn't change
_ctrlenv-show-env-contents() {
    env_contents="${1}/latest-released/env_contents.txt"
    if [ -f "${env_contents}" ]; then
        if [ -z "${2}" ]; then
            echo "\"ctrlenv-activate\" activates a python environment with the following libraries (and their dependencies):"
        else
            echo "\"ctrlenv-activate ${2}\" activates a python environment with the following libraries (and their dependencies):"
        fi
        cat "${env_contents}"
    else
        echo "Cannot check environment contents for ctrlenv-activate, release is missing env_contents.txt"
    fi
}
