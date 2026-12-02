// Write the NWB files (aind-ecephys-nwb): one per block/segment with all streams, the session metadata, the electrodes,
// raw data (write_raw) and the LFP computed per row by NWB_LFP (read in place)
process NWB_ECEPHYS {
    tag 'nwb-ecephys'
    label 'process_cpu'

    input:
    path session, stageAs: 'ecephys_session/*'   // the session's metadata files (data_description.json, ...)
    path jobs
    val lfp                                       // the LFP Zarrs' locations (read in place, not staged)

    output:
    path '*.nwb', emit: nwb

    script:
    def lfp_arg = lfp ? "--lfp ${[lfp].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running nwb_ecephys.py..."
    nwb_ecephys.py \\
        --session ecephys_session \\
        --job ${[jobs].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${lfp_arg} \\
        --n-jobs ${task.cpus} \\
        --backend '${params.nwb_ecephys.backend}' \\
        --stub '${params.nwb_ecephys.stub}' \\
        --stub_seconds '${params.nwb_ecephys.stub_seconds}' \\
        --write_lfp '${params.nwb_ecephys.write_lfp}' \\
        --write_raw '${params.nwb_ecephys.write_raw}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    touch ecephys_session_block0_recording1.nwb
    """
}
