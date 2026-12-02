// Spike sorting with Kilosort 4 (aind-ephys-spikesort-kilosort4)
process KILOSORT4_SPIKESORT {
    tag 'spikesort-kilosort4'
    label 'process_gpu'

    input:
    tuple val(meta), path(preprocessed), path(binary), path(motion)

    output:
    tuple val(meta), path('spikesorted_*', arity: '1'), emit: spikesorted
    tuple val(meta), path('spikesortedmotion_*', arity: '0..*'), emit: motion
    tuple val(meta), path('data_process_spikesorting_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA

    script:
    def binary_arg = binary ? "--binary ${[binary].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running spikesort_kilosort4.py..."
    spikesort_kilosort4.py \\
        --preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${binary_arg} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --job_kwargs.chunk_duration '${params.spikesorting.kilosort4.job_kwargs.chunk_duration}' \\
        --job_kwargs.progress_bar '${params.spikesorting.kilosort4.job_kwargs.progress_bar}' \\
        --skip_motion_correction '${params.spikesorting.kilosort4.skip_motion_correction}' \\
        --min_drift_channels '${params.spikesorting.kilosort4.min_drift_channels}' \\
        --raise_if_fails '${params.spikesorting.kilosort4.raise_if_fails}' \\
        --clear_cache '${params.spikesorting.kilosort4.clear_cache}' \\
        --sorter.batch_size '${params.spikesorting.kilosort4.sorter.batch_size}' \\
        --sorter.nblocks '${params.spikesorting.kilosort4.sorter.nblocks}' \\
        --sorter.Th_universal '${params.spikesorting.kilosort4.sorter.Th_universal}' \\
        --sorter.Th_learned '${params.spikesorting.kilosort4.sorter.Th_learned}' \\
        --sorter.do_CAR '${params.spikesorting.kilosort4.sorter.do_CAR}' \\
        --sorter.invert_sign '${params.spikesorting.kilosort4.sorter.invert_sign}' \\
        --sorter.nt '${params.spikesorting.kilosort4.sorter.nt}' \\
        --sorter.shift '${params.spikesorting.kilosort4.sorter.shift}' \\
        --sorter.scale '${params.spikesorting.kilosort4.sorter.scale}' \\
        --sorter.artifact_threshold '${params.spikesorting.kilosort4.sorter.artifact_threshold}' \\
        --sorter.nskip '${params.spikesorting.kilosort4.sorter.nskip}' \\
        --sorter.whitening_range '${params.spikesorting.kilosort4.sorter.whitening_range}' \\
        --sorter.highpass_cutoff '${params.spikesorting.kilosort4.sorter.highpass_cutoff}' \\
        --sorter.binning_depth '${params.spikesorting.kilosort4.sorter.binning_depth}' \\
        --sorter.sig_interp '${params.spikesorting.kilosort4.sorter.sig_interp}' \\
        --sorter.drift_smoothing ${params.spikesorting.kilosort4.sorter.drift_smoothing?.join(' ') ?: 'null'} \\
        --sorter.nt0min '${params.spikesorting.kilosort4.sorter.nt0min}' \\
        --sorter.dmin '${params.spikesorting.kilosort4.sorter.dmin}' \\
        --sorter.dminx '${params.spikesorting.kilosort4.sorter.dminx}' \\
        --sorter.min_template_size '${params.spikesorting.kilosort4.sorter.min_template_size}' \\
        --sorter.template_sizes '${params.spikesorting.kilosort4.sorter.template_sizes}' \\
        --sorter.nearest_chans '${params.spikesorting.kilosort4.sorter.nearest_chans}' \\
        --sorter.nearest_templates '${params.spikesorting.kilosort4.sorter.nearest_templates}' \\
        --sorter.max_channel_distance '${params.spikesorting.kilosort4.sorter.max_channel_distance}' \\
        --sorter.templates_from_data '${params.spikesorting.kilosort4.sorter.templates_from_data}' \\
        --sorter.n_templates '${params.spikesorting.kilosort4.sorter.n_templates}' \\
        --sorter.n_pcs '${params.spikesorting.kilosort4.sorter.n_pcs}' \\
        --sorter.Th_single_ch '${params.spikesorting.kilosort4.sorter.Th_single_ch}' \\
        --sorter.acg_threshold '${params.spikesorting.kilosort4.sorter.acg_threshold}' \\
        --sorter.ccg_threshold '${params.spikesorting.kilosort4.sorter.ccg_threshold}' \\
        --sorter.cluster_downsampling '${params.spikesorting.kilosort4.sorter.cluster_downsampling}' \\
        --sorter.x_centers '${params.spikesorting.kilosort4.sorter.x_centers}' \\
        --sorter.duplicate_spike_ms '${params.spikesorting.kilosort4.sorter.duplicate_spike_ms}' \\
        --sorter.save_preprocessed_copy '${params.spikesorting.kilosort4.sorter.save_preprocessed_copy}' \\
        --sorter.torch_device '${params.spikesorting.kilosort4.sorter.torch_device}' \\
        --sorter.bad_channels '${params.spikesorting.kilosort4.sorter.bad_channels}' \\
        --sorter.clear_cache '${params.spikesorting.kilosort4.sorter.clear_cache}' \\
        --sorter.save_extra_vars '${params.spikesorting.kilosort4.sorter.save_extra_vars}' \\
        --sorter.do_correction '${params.spikesorting.kilosort4.sorter.do_correction}' \\
        --sorter.keep_good_only '${params.spikesorting.kilosort4.sorter.keep_good_only}' \\
        --sorter.skip_kilosort_preprocessing '${params.spikesorting.kilosort4.sorter.skip_kilosort_preprocessing}' \\
        --sorter.use_binary_file '${params.spikesorting.kilosort4.sorter.use_binary_file}' \\
        --sorter.delete_recording_dat '${params.spikesorting.kilosort4.sorter.delete_recording_dat}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "spikesorted_${meta.id}"
    touch "data_process_spikesorting_${meta.id}.json"
    """
}
