// Remove duplicates, compute extensions and quality metrics (aind-ephys-postprocessing)
process EPHYS_POSTPROCESSING {
    tag 'postprocessing'
    label 'process_cpu'

    input:
    tuple val(meta), path(job), path(preprocessed), path(binary), path(motion), path(spikesorted)
    path session, stageAs: 'ecephys_session/*'   // the session's metadata files (data_description.json, ...)

    output:
    tuple val(meta), path('postprocessed_*', arity: '1'), emit: postprocessed
    tuple val(meta), path('data_process_postprocessing_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA
    tuple val(meta), path('postprocessing_*', arity: '0..*'), emit: metadata

    script:
    def binary_arg = binary ? "--binary ${[binary].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    def motion_arg = motion ? "--motion ${[motion].flatten().collect { f -> "'${f}'" }.join(' ')}" : ''
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running postprocessing.py..."
    postprocessing.py \\
        --session ecephys_session \\
        --job ${[job].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        --preprocessed ${[preprocessed].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        ${binary_arg} \\
        ${motion_arg} \\
        --spikesorted ${[spikesorted].flatten().collect { f -> "'${f}'" }.join(' ')} \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --job_kwargs.chunk_duration '${params.postprocessing.job_kwargs.chunk_duration}' \\
        --job_kwargs.progress_bar '${params.postprocessing.job_kwargs.progress_bar}' \\
        --use_motion_corrected '${params.postprocessing.use_motion_corrected}' \\
        --sparsity.method '${params.postprocessing.sparsity.method}' \\
        --sparsity.radius_um '${params.postprocessing.sparsity.radius_um}' \\
        --duplicate_threshold '${params.postprocessing.duplicate_threshold}' \\
        --return_in_uV '${params.postprocessing.return_in_uV}' \\
        --extensions.random_spikes.max_spikes_per_unit '${params.postprocessing.extensions.random_spikes?.max_spikes_per_unit}' \\
        --extensions.random_spikes.method '${params.postprocessing.extensions.random_spikes?.method}' \\
        --extensions.random_spikes.margin_size '${params.postprocessing.extensions.random_spikes?.margin_size}' \\
        --extensions.random_spikes.seed '${params.postprocessing.extensions.random_spikes?.seed}' \\
        --extensions.noise_levels.random_slices_kwargs.num_chunks_per_segment '${params.postprocessing.extensions.noise_levels?.random_slices_kwargs?.num_chunks_per_segment}' \\
        --extensions.noise_levels.random_slices_kwargs.chunk_size '${params.postprocessing.extensions.noise_levels?.random_slices_kwargs?.chunk_size}' \\
        --extensions.noise_levels.random_slices_kwargs.seed '${params.postprocessing.extensions.noise_levels?.random_slices_kwargs?.seed}' \\
        --extensions.waveforms.ms_before '${params.postprocessing.extensions.waveforms?.ms_before}' \\
        --extensions.waveforms.ms_after '${params.postprocessing.extensions.waveforms?.ms_after}' \\
        --extensions.waveforms.dtype '${params.postprocessing.extensions.waveforms?.dtype}' \\
        --extensions.template_similarity.method '${params.postprocessing.extensions.template_similarity?.method}' \\
        --extensions.correlograms.window_ms '${params.postprocessing.extensions.correlograms?.window_ms}' \\
        --extensions.correlograms.bin_ms '${params.postprocessing.extensions.correlograms?.bin_ms}' \\
        --extensions.isi_histograms.window_ms '${params.postprocessing.extensions.isi_histograms?.window_ms}' \\
        --extensions.isi_histograms.bin_ms '${params.postprocessing.extensions.isi_histograms?.bin_ms}' \\
        --extensions.unit_locations.method '${params.postprocessing.extensions.unit_locations?.method}' \\
        --extensions.spike_locations.method '${params.postprocessing.extensions.spike_locations?.method}' \\
        --extensions.template_metrics.upsampling_factor '${params.postprocessing.extensions.template_metrics?.upsampling_factor}' \\
        --extensions.template_metrics.include_multi_channel_metrics '${params.postprocessing.extensions.template_metrics?.include_multi_channel_metrics}' \\
        --extensions.principal_components.n_components '${params.postprocessing.extensions.principal_components?.n_components}' \\
        --extensions.principal_components.mode '${params.postprocessing.extensions.principal_components?.mode}' \\
        --extensions.principal_components.whiten '${params.postprocessing.extensions.principal_components?.whiten}' \\
        --extensions.quality_metrics.metric_names ${params.postprocessing.extensions.quality_metrics?.metric_names?.join(' ') ?: 'null'} \\
        --extensions.quality_metrics.metric_params.presence_ratio.bin_duration_s '${params.postprocessing.extensions.quality_metrics?.metric_params?.presence_ratio?.bin_duration_s}' \\
        --extensions.quality_metrics.metric_params.snr.method '${params.postprocessing.extensions.quality_metrics?.metric_params?.snr?.method}' \\
        --extensions.quality_metrics.metric_params.isi_violation.isi_threshold_ms '${params.postprocessing.extensions.quality_metrics?.metric_params?.isi_violation?.isi_threshold_ms}' \\
        --extensions.quality_metrics.metric_params.isi_violation.min_isi_ms '${params.postprocessing.extensions.quality_metrics?.metric_params?.isi_violation?.min_isi_ms}' \\
        --extensions.quality_metrics.metric_params.rp_violation.refractory_period_ms '${params.postprocessing.extensions.quality_metrics?.metric_params?.rp_violation?.refractory_period_ms}' \\
        --extensions.quality_metrics.metric_params.rp_violation.censored_period_ms '${params.postprocessing.extensions.quality_metrics?.metric_params?.rp_violation?.censored_period_ms}' \\
        --extensions.quality_metrics.metric_params.sliding_rp_violation.bin_size_ms '${params.postprocessing.extensions.quality_metrics?.metric_params?.sliding_rp_violation?.bin_size_ms}' \\
        --extensions.quality_metrics.metric_params.sliding_rp_violation.window_size_s '${params.postprocessing.extensions.quality_metrics?.metric_params?.sliding_rp_violation?.window_size_s}' \\
        --extensions.quality_metrics.metric_params.sliding_rp_violation.exclude_ref_period_below_ms '${params.postprocessing.extensions.quality_metrics?.metric_params?.sliding_rp_violation?.exclude_ref_period_below_ms}' \\
        --extensions.quality_metrics.metric_params.sliding_rp_violation.max_ref_period_ms '${params.postprocessing.extensions.quality_metrics?.metric_params?.sliding_rp_violation?.max_ref_period_ms}' \\
        --extensions.quality_metrics.metric_params.sliding_rp_violation.contamination_values '${params.postprocessing.extensions.quality_metrics?.metric_params?.sliding_rp_violation?.contamination_values}' \\
        --extensions.quality_metrics.metric_params.amplitude_cutoff.num_histogram_bins '${params.postprocessing.extensions.quality_metrics?.metric_params?.amplitude_cutoff?.num_histogram_bins}' \\
        --extensions.quality_metrics.metric_params.amplitude_cutoff.histogram_smoothing_value '${params.postprocessing.extensions.quality_metrics?.metric_params?.amplitude_cutoff?.histogram_smoothing_value}' \\
        --extensions.quality_metrics.metric_params.amplitude_cutoff.amplitudes_bins_min_ratio '${params.postprocessing.extensions.quality_metrics?.metric_params?.amplitude_cutoff?.amplitudes_bins_min_ratio}' \\
        --extensions.quality_metrics.metric_params.amplitude_cv.average_num_spikes_per_bin '${params.postprocessing.extensions.quality_metrics?.metric_params?.amplitude_cv?.average_num_spikes_per_bin}' \\
        --extensions.quality_metrics.metric_params.amplitude_cv.percentiles ${params.postprocessing.extensions.quality_metrics?.metric_params?.amplitude_cv?.percentiles?.join(' ') ?: 'null'} \\
        --extensions.quality_metrics.metric_params.amplitude_cv.min_num_bins '${params.postprocessing.extensions.quality_metrics?.metric_params?.amplitude_cv?.min_num_bins}' \\
        --extensions.quality_metrics.metric_params.amplitude_cv.amplitude_extension '${params.postprocessing.extensions.quality_metrics?.metric_params?.amplitude_cv?.amplitude_extension}' \\
        --extensions.quality_metrics.metric_params.noise_cutoff.high_quantile '${params.postprocessing.extensions.quality_metrics?.metric_params?.noise_cutoff?.high_quantile}' \\
        --extensions.quality_metrics.metric_params.noise_cutoff.low_quantile '${params.postprocessing.extensions.quality_metrics?.metric_params?.noise_cutoff?.low_quantile}' \\
        --extensions.quality_metrics.metric_params.noise_cutoff.n_bins '${params.postprocessing.extensions.quality_metrics?.metric_params?.noise_cutoff?.n_bins}' \\
        --extensions.quality_metrics.metric_params.sd_ratio.censored_period_ms '${params.postprocessing.extensions.quality_metrics?.metric_params?.sd_ratio?.censored_period_ms}' \\
        --extensions.quality_metrics.metric_params.sd_ratio.correct_for_drift '${params.postprocessing.extensions.quality_metrics?.metric_params?.sd_ratio?.correct_for_drift}' \\
        --extensions.quality_metrics.metric_params.sd_ratio.correct_for_template_itself '${params.postprocessing.extensions.quality_metrics?.metric_params?.sd_ratio?.correct_for_template_itself}' \\
        --extensions.quality_metrics.metric_params.firing_range.bin_size_s '${params.postprocessing.extensions.quality_metrics?.metric_params?.firing_range?.bin_size_s}' \\
        --extensions.quality_metrics.metric_params.firing_range.percentiles ${params.postprocessing.extensions.quality_metrics?.metric_params?.firing_range?.percentiles?.join(' ') ?: 'null'} \\
        --extensions.quality_metrics.metric_params.nearest_neighbor.max_spikes '${params.postprocessing.extensions.quality_metrics?.metric_params?.nearest_neighbor?.max_spikes}' \\
        --extensions.quality_metrics.metric_params.nearest_neighbor.n_neighbors '${params.postprocessing.extensions.quality_metrics?.metric_params?.nearest_neighbor?.n_neighbors}' \\
        --extensions.quality_metrics.metric_params.silhouette.method ${params.postprocessing.extensions.quality_metrics?.metric_params?.silhouette?.method?.join(' ') ?: 'null'}

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "postprocessed_${meta.id}.zarr"
    touch "data_process_postprocessing_${meta.id}.json"
    """
}
