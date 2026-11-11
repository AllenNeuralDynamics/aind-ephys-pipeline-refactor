// One sample sheet row: the Zarr stream (read in place on S3) sliced to its interval, split into jobs per segment/shank
process EPHYS_JOBDISPATCH {
    tag "${meta.id}"
    label 'process_cpu'

    input:
    tuple val(meta), val(zarr), val(start), val(end)   // one sample sheet row; zarr is an s3:// URI (never staged)
    path session, stageAs: 'ecephys_session/*'          // the session's metadata files (data_description.json, ...)

    output:
    path 'job_*.json', emit: jobs
    path 'max_duration.txt', emit: max_duration_file  // file containing the value

    script:
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running job_dispatch.py..."
    job_dispatch.py \\
        --session ecephys_session \\
        --id '${meta.id}' \\
        --zarr '${zarr}' \\
        --start '${start}' \\
        --end '${end}' \\
        --split_segments '${params.job_dispatch.split_segments}' \\
        --split_groups '${params.job_dispatch.split_groups}' \\
        --skip_timestamps_check '${params.job_dispatch.skip_timestamps_check}'
    MAX_DURATION_MIN=\$(job_dispatch_get_max_recording_duration_min.py --jobs job_*.json)
    echo "\$MAX_DURATION_MIN" > max_duration.txt

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    touch job_${meta.id}.json
    echo 10 > max_duration.txt
    """
}
