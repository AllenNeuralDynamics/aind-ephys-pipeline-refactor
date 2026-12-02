// QC thresholds and UnitRefine/Bombcell unit classification (aind-ephys-curation)
process EPHYS_CURATION {
    tag 'curation'
    label 'process_cpu'

    input:
    tuple val(meta), val(postprocessed)   // the analyzer's location (read in place, not staged)

    output:
    tuple val(meta), path('unit_labels_*.csv', arity: '0..*'), emit: unit_labels
    tuple val(meta), path('curation_*.json', arity: '0..*'), emit: curation
    tuple val(meta), path('curated_*', type: 'dir', arity: '0..*'), emit: curated   // curated sorting + curation.json
    tuple val(meta), path('unit_merges_*.json', arity: '0..*'), emit: merges
    tuple val(meta), path('{qc_*.npy,unit_classifier_*.csv}', arity: '0..*'), emit: mock
    tuple val(meta), path('data_process_curation_*.json', arity: '0..*'), emit: data_process, topic: data_process   // gathered by EPHYS_METADATA

    script:
    """
    #!/usr/bin/env bash
    set -e

    echo "[${task.tag}] running curation.py..."
    curation.py \\
        --postprocessed '${postprocessed}' \\
        --n-jobs ${task.cpus} \\
        --pipeline-url ${workflow.manifest.homePage} \\
        --job_kwargs.chunk_duration '${params.curation.job_kwargs.chunk_duration}' \\
        --job_kwargs.progress_bar '${params.curation.job_kwargs.progress_bar}' \\
        --qc_thresholds.rp_contamination.less '${params.curation.qc_thresholds.rp_contamination.less}' \\
        --qc_thresholds.presence_ratio.greater '${params.curation.qc_thresholds.presence_ratio.greater}' \\
        --qc_thresholds.amplitude_cutoff.less '${params.curation.qc_thresholds.amplitude_cutoff.less}' \\
        --unitrefine.noise_neural_classifier '${params.curation.unitrefine.noise_neural_classifier}' \\
        --unitrefine.sua_mua_classifier '${params.curation.unitrefine.sua_mua_classifier}' \\
        --bombcell.noise.num_positive_peaks.greater '${params.curation.bombcell.noise.num_positive_peaks.greater}' \\
        --bombcell.noise.num_positive_peaks.less '${params.curation.bombcell.noise.num_positive_peaks.less}' \\
        --bombcell.noise.num_negative_peaks.greater '${params.curation.bombcell.noise.num_negative_peaks.greater}' \\
        --bombcell.noise.num_negative_peaks.less '${params.curation.bombcell.noise.num_negative_peaks.less}' \\
        --bombcell.noise.peak_to_trough_duration.greater '${params.curation.bombcell.noise.peak_to_trough_duration.greater}' \\
        --bombcell.noise.peak_to_trough_duration.less '${params.curation.bombcell.noise.peak_to_trough_duration.less}' \\
        --bombcell.noise.waveform_baseline_flatness.greater '${params.curation.bombcell.noise.waveform_baseline_flatness.greater}' \\
        --bombcell.noise.waveform_baseline_flatness.less '${params.curation.bombcell.noise.waveform_baseline_flatness.less}' \\
        --bombcell.noise.peak_after_to_trough_ratio.greater '${params.curation.bombcell.noise.peak_after_to_trough_ratio.greater}' \\
        --bombcell.noise.peak_after_to_trough_ratio.less '${params.curation.bombcell.noise.peak_after_to_trough_ratio.less}' \\
        --bombcell.noise.exp_decay.greater '${params.curation.bombcell.noise.exp_decay.greater}' \\
        --bombcell.noise.exp_decay.less '${params.curation.bombcell.noise.exp_decay.less}' \\
        --bombcell.mua.amplitude_median.greater '${params.curation.bombcell.mua.amplitude_median.greater}' \\
        --bombcell.mua.amplitude_median.less '${params.curation.bombcell.mua.amplitude_median.less}' \\
        --bombcell.mua.amplitude_median.abs '${params.curation.bombcell.mua.amplitude_median.abs}' \\
        --bombcell.mua.snr.greater '${params.curation.bombcell.mua.snr.greater}' \\
        --bombcell.mua.snr.less '${params.curation.bombcell.mua.snr.less}' \\
        --bombcell.mua.amplitude_cutoff.greater '${params.curation.bombcell.mua.amplitude_cutoff.greater}' \\
        --bombcell.mua.amplitude_cutoff.less '${params.curation.bombcell.mua.amplitude_cutoff.less}' \\
        --bombcell.mua.num_spikes.greater '${params.curation.bombcell.mua.num_spikes.greater}' \\
        --bombcell.mua.num_spikes.less '${params.curation.bombcell.mua.num_spikes.less}' \\
        --bombcell.mua.rp_contamination.greater '${params.curation.bombcell.mua.rp_contamination.greater}' \\
        --bombcell.mua.rp_contamination.less '${params.curation.bombcell.mua.rp_contamination.less}' \\
        --bombcell.mua.presence_ratio.greater '${params.curation.bombcell.mua.presence_ratio.greater}' \\
        --bombcell.mua.presence_ratio.less '${params.curation.bombcell.mua.presence_ratio.less}' \\
        --bombcell.mua.drift_ptp.greater '${params.curation.bombcell.mua.drift_ptp.greater}' \\
        --bombcell.mua.drift_ptp.less '${params.curation.bombcell.mua.drift_ptp.less}' \\
        --bombcell.non-somatic.peak_before_to_trough_ratio.greater '${params.curation.bombcell['non-somatic'].peak_before_to_trough_ratio.greater}' \\
        --bombcell.non-somatic.peak_before_to_trough_ratio.less '${params.curation.bombcell['non-somatic'].peak_before_to_trough_ratio.less}' \\
        --bombcell.non-somatic.peak_before_width.greater '${params.curation.bombcell['non-somatic'].peak_before_width.greater}' \\
        --bombcell.non-somatic.peak_before_width.less '${params.curation.bombcell['non-somatic'].peak_before_width.less}' \\
        --bombcell.non-somatic.trough_width.greater '${params.curation.bombcell['non-somatic'].trough_width.greater}' \\
        --bombcell.non-somatic.trough_width.less '${params.curation.bombcell['non-somatic'].trough_width.less}' \\
        --bombcell.non-somatic.peak_before_to_peak_after_ratio.greater '${params.curation.bombcell['non-somatic'].peak_before_to_peak_after_ratio.greater}' \\
        --bombcell.non-somatic.peak_before_to_peak_after_ratio.less '${params.curation.bombcell['non-somatic'].peak_before_to_peak_after_ratio.less}' \\
        --bombcell.non-somatic.main_peak_to_trough_ratio.greater '${params.curation.bombcell['non-somatic'].main_peak_to_trough_ratio.greater}' \\
        --bombcell.non-somatic.main_peak_to_trough_ratio.less '${params.curation.bombcell['non-somatic'].main_peak_to_trough_ratio.less}' \\
        --noise_strategy '${params.curation.noise_strategy}' \\
        --slay.template_similarity.templates_diff '${params.curation.slay.template_similarity.templates_diff}' \\
        --slay.slay.k1 '${params.curation.slay.slay.k1}' \\
        --slay.slay.k2 '${params.curation.slay.slay.k2}' \\
        --slay.slay.slay_threshold '${params.curation.slay.slay.slay_threshold}'

    echo "[${task.tag}] completed!"
    """

    stub:
    """
    mkdir "curated_${meta.id}"
    touch "curated_${meta.id}/curation.json" "unit_labels_${meta.id}.csv" "curation_${meta.id}.json" "unit_merges_${meta.id}.json" "data_process_curation_${meta.id}.json"
    """
}
