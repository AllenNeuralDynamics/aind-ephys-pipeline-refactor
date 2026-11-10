// Split the session into one job per probe/shank (aind-ephys-job-dispatch)
process EPHYS_JOBDISPATCH {
    tag 'job-dispatch'
    label 'process_cpu'

    input:
    path session, stageAs: 'ecephys_session'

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
        --split_segments '${params.job_dispatch.split_segments}' \\
        --split_groups '${params.job_dispatch.split_groups}' \\
        --debug '${params.job_dispatch.debug}' \\
        --debug_duration '${params.job_dispatch.debug_duration}' \\
        --skip_timestamps_check '${params.job_dispatch.skip_timestamps_check}' \\
        --multi_session '${params.job_dispatch.multi_session}' \\
        --input '${params.job_dispatch.input}' \\
        --spikeinterface_info '${params.job_dispatch.spikeinterface_info}'
    MAX_DURATION_MIN=\$(job_dispatch_get_max_recording_duration_min.py --jobs job_*.json)
    echo "\$MAX_DURATION_MIN" > max_duration.txt

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    touch job_0.json job_1.json
    echo 10 > max_duration.txt
    """
}
