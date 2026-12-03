// The LFP of one sample sheet row (aind-ecephys-nwb), in parallel with the other rows: per recording segment, the
// row's shanks recombined, filtered/resampled (or the LFP stream), re-referenced, subsampled and saved as a Zarr
process NWB_LFP {
    tag "${meta.id}"
    label 'process_cpu'

    input:
    tuple val(meta), path(jobs)   // the row's job_<recording>.json files (one per segment and shank)

    output:
    tuple val(meta), path('lfp_*.zarr', type: 'dir', arity: '1..*'), emit: lfp

    script:
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running nwb_lfp.py..."
    nwb_lfp.py \\
        --job ${[jobs].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        --n-jobs ${task.cpus} \\
        --stub '${params.nwb_ecephys_stub}' \\
        --stub_seconds '${params.nwb_ecephys_stub_seconds}' \\
        --lfp_temporal_factor '${params.nwb_ecephys_lfp_temporal_factor}' \\
        --lfp_spatial_factor '${params.nwb_ecephys_lfp_spatial_factor}' \\
        --lfp_highpass_freq_min '${params.nwb_ecephys_lfp_highpass_freq_min}' \\
        --surface_channel_agar_probes_indices '${params.nwb_ecephys_surface_channel_agar_probes_indices}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "lfp_${meta.id}.zarr"
    """
}
