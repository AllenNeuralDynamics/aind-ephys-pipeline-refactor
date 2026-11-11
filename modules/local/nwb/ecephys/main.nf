// Write raw/LFP electrophysiology to NWB (aind-ecephys-nwb)
process NWB_ECEPHYS {
    tag 'nwb-ecephys'
    label 'process_cpu'

    input:
    path session, stageAs: 'ecephys_session/*'   // the session's metadata files (data_description.json, ...)
    path jobs

    output:
    path '*.nwb', emit: nwb

    script:
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running nwb_ecephys.py..."
    nwb_ecephys.py \\
        --session ecephys_session \\
        --job ${jobs} \\
        --n-jobs ${task.cpus} \\
        --backend '${params.nwb_ecephys.backend}' \\
        --stub '${params.nwb_ecephys.stub}' \\
        --stub_seconds '${params.nwb_ecephys.stub_seconds}' \\
        --write_lfp '${params.nwb_ecephys.write_lfp}' \\
        --write_raw '${params.nwb_ecephys.write_raw}' \\
        --lfp_temporal_factor '${params.nwb_ecephys.lfp_temporal_factor}' \\
        --lfp_spatial_factor '${params.nwb_ecephys.lfp_spatial_factor}' \\
        --lfp_highpass_freq_min '${params.nwb_ecephys.lfp_highpass_freq_min}' \\
        --surface_channel_agar_probes_indices '${params.nwb_ecephys.surface_channel_agar_probes_indices}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    touch ecephys_session_block0_recording1.nwb
    """
}
