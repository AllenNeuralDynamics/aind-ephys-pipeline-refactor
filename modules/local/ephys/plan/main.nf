// One sample sheet row: open its stream in place (metadata and timestamps only), slice the interval and split it into
// one job per recording segment and shank (job_<recording>.json). The workflow preprocesses each job in its own task.
process EPHYS_PLAN {
    tag "${meta.id}"
    label 'process_single'

    input:
    tuple val(meta), val(format), val(zarr), val(lfp), val(session_name), val(start), val(end)   // the row (zarr / lfp: read in place)
    path session, stageAs: 'ecephys_session/*'   // the session's metadata files (data_description.json, ...)

    output:
    tuple val(meta), path('job_*.json', arity: '1..*'), emit: jobs

    script:
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running plan_jobs.py..."
    plan_jobs.py \\
        --session ecephys_session \\
        --id '${meta.id}' \\
        --format '${format}' \\
        --zarr '${zarr}' \\
        --lfp '${lfp}' \\
        --session-name '${session_name}' \\
        --start '${start}' \\
        --end '${end}' \\
        --split_segments '${params.preprocessing_split_segments}' \\
        --split_groups '${params.preprocessing_split_groups}' \\
        --skip_timestamps_check '${params.preprocessing_skip_timestamps_check}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    # two shanks per row, so the per-shank fan-out is exercised
    touch job_${meta.id}_recording1_group0.json job_${meta.id}_recording1_group1.json
    """
}
