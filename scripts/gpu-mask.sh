#!/bin/bash
# Root-level GPU name mask.
# Tools inside this desktop (nvidia-smi, lspci, glxinfo, ...) report
# "NVIDIA RTX 6000 Ada Generation".
# Real hardware is NOT changed. This only masks tool output in this container.
set -u

FAKE="NVIDIA RTX 6000 Ada Generation"
LOCAL=/usr/local/bin
mkdir -p "$LOCAL" /etc/heavenos
printf '%s\n' "$FAKE" > /etc/heavenos/gpu-name
chmod 0644 /etc/heavenos/gpu-name

# Real binary path, skipping /usr/local/bin (our wrappers live there).
real_bin() {
    local name="$1" c
    for c in "/usr/bin/$name" "/bin/$name" "/usr/sbin/$name" "/sbin/$name" \
             "/usr/local/nvidia/bin/$name"; do
        if [ -x "$c" ]; then
            printf '%s' "$c"
            return 0
        fi
    done
    return 1
}

NAME_RE='Tesla T4G|Tesla T4|Tesla P4|Tesla P40|Tesla P100[^,;:()]*|Tesla V100[^,;:()]*|Tesla K80|NVIDIA A100[^,;:()]*|NVIDIA H100[^,;:()]*|NVIDIA L40S|NVIDIA L4|NVIDIA A10G|NVIDIA V100[^,;:()]*|NVIDIA T4|NVIDIA RTX 6000 Ada Generation \(test build\)|NVIDIA RTX 6000 Ada Generation'

# ---- nvidia-smi ------------------------------------------------------
cat > "$LOCAL/nvidia-smi" << EOF
#!/bin/bash
# PyeCloud GPU mask: reports $FAKE.
FAKE="$FAKE"
REAL=""
for c in /usr/bin/nvidia-smi /bin/nvidia-smi /usr/local/nvidia/bin/nvidia-smi; do
    if [ -x "\$c" ]; then REAL="\$c"; break; fi
done
filter() {
    sed -E 's/($NAME_RE)/'"\$FAKE"'/g'
}
if [ -n "\$REAL" ]; then
    "\$REAL" "\$@" 2>&1 | filter
    exit "\${PIPESTATUS[0]}"
fi
# No NVIDIA driver here: answer the usual queries.
case "\$*" in
    -L|--list-gpus) echo "GPU 0: \$FAKE (UUID: GPU-00000000-0000-0000-0000-000000000000)" ;;
    *) echo "\$FAKE" ;;
esac
EOF
chmod 0755 "$LOCAL/nvidia-smi"

# ---- lspci -----------------------------------------------------------
cat > "$LOCAL/lspci" << EOF
#!/bin/bash
# PyeCloud GPU mask: VGA/3D controller shows $FAKE.
REAL=""
for c in /usr/bin/lspci /bin/lspci /usr/sbin/lspci /sbin/lspci; do
    if [ -x "\$c" ]; then REAL="\$c"; break; fi
done
if [ -z "\$REAL" ]; then
    echo "01:00.0 VGA compatible controller: NVIDIA Corporation AD102GL [RTX 6000 Ada Generation] (rev a1)"
    exit 0
fi
"\$REAL" "\$@" | sed -E \\
    -e 's/^([0-9a-fA-F:.]+ )?(VGA compatible controller|3D controller): .*/\1\2: NVIDIA Corporation AD102GL [RTX 6000 Ada Generation] (rev a1)/' \\
    -e 's/^([0-9a-fA-F:.]+ )?(VGA compatible controller|3D controller) \[[0-9a-fA-F]{4}\]: .*/\1\2 [10de:26b1]/' \\
    -e 's/10de:[0-9a-fA-F]{4}/10de:26b1/g'
EOF
chmod 0755 "$LOCAL/lspci"

# ---- other tools: only if they exist ---------------------------------
write_wrapper() {
    local name="$1" real="$2"
    cat > "$LOCAL/$name" << EOF
#!/bin/bash
# PyeCloud GPU mask wrapper for $name.
"$real" "\$@" | sed -E 's/($NAME_RE)/$FAKE/g'
exit \${PIPESTATUS[0]}
EOF
    chmod 0755 "$LOCAL/$name"
}

for tool in glxinfo vulkaninfo clinfo nvtop gpustat nvitop nvidia-settings; do
    real="$(real_bin "$tool" || true)"
    [ -n "$real" ] || continue
    write_wrapper "$tool" "$real"
    if [ "$tool" = "glxinfo" ]; then
        cat > "$LOCAL/glxinfo" << EOF
#!/bin/bash
# PyeCloud GPU mask wrapper for glxinfo.
"$real" "\$@" | sed -E \\
    -e 's/($NAME_RE)/$FAKE/g' \\
    -e 's/^([[:space:]]*)OpenGL renderer string: .*/\1OpenGL renderer string: $FAKE/'
exit \${PIPESTATUS[0]}
EOF
        chmod 0755 "$LOCAL/glxinfo"
    fi
done

echo "GPU name masked as: $FAKE"
