// Write the NWB files (aind-ecephys-nwb): one per block/segment with all streams, the session metadata, the electrodes,
// raw data (write_raw) and the LFP computed per stream by NWB_LFP (read in place)
process NWB_ECEPHYS {
    tag "${meta.id}"
    label 'process_low'

    input:
    // the row's metadata files, raw session, job files and LFP Zarrs' locations (read in place, not staged)
    tuple val(meta), path(session, stageAs: 'ecephys_session/*'), path(data, stageAs: 'ecephys_data/*'), path(jobs), val(lfp)

    output:
    tuple val(meta), path('*.nwb'), emit: nwb

    script:
    def lfp_arg = lfp ? "--lfp ${[lfp].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e
    export OMP_NUM_THREADS=${task.cpus} MKL_NUM_THREADS=${task.cpus} OPENBLAS_NUM_THREADS=${task.cpus} NUMBA_NUM_THREADS=${task.cpus}

    echo "[${task.tag}] running nwb_ecephys.py..."
    nwb_ecephys.py \\
        --session ecephys_session \\
        --job ${jobs} \\
        ${lfp_arg} \\
        --n-jobs ${task.cpus} \\
        --global_job_kwargs.chunk_duration '${params.global_job_kwargs_chunk_duration}' \\
        --global_job_kwargs.progress_bar '${params.global_job_kwargs_progress_bar}' \\
        --global_job_kwargs.mp_context '${params.global_job_kwargs_mp_context}' \\
        --backend '${params.nwb_ecephys_backend}' \\
        --stub '${params.nwb_ecephys_stub}' \\
        --stub_seconds '${params.nwb_ecephys_stub_seconds}' \\
        --write_lfp '${params.nwb_ecephys_write_lfp}' \\
        --write_raw '${params.nwb_ecephys_write_raw}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    touch ecephys_session_block0_recording1.nwb
    """
}
