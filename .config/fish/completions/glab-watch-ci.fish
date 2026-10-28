# Fetch a bounded list only when completing a target. Fail quietly outside GitLab repos.
function __glab_watch_ci_targets --argument-names kind
    set -l tokens (commandline -opc)
    set -e tokens[1]
    if test "$tokens[1]" = watch-ci
        set -e tokens[1]
    end
    # The option being completed does not have its value yet.
    if test $kind = jobs; and contains -- "$tokens[-1]" -j --job
        set -e tokens[-1]
    end
    if test $kind = pipelines; and contains -- "$tokens[-1]" -p --pipeline
        set -e tokens[-1]
    end
    argparse 'C/directory=' 'R/repo=' 'j/job=' 'p/pipeline=' no-wait json h/help -- $tokens 2>/dev/null
    or return

    set -l repository $_flag_repo
    if set -q _flag_directory
        set repository (command git -C "$_flag_directory" remote get-url origin 2>/dev/null)
        or return
    end

    if test $kind = merge_requests
        # Do not suggest a second positional target or values for another option.
        set -l previous (commandline -opc)[-1]
        contains -- $previous -C --directory -R --repo -j --job -p --pipeline; and return
        set -q _flag_job; and return
        set -q _flag_pipeline; and return
        test (count $argv) -eq 0; or return
    end

    set -l project (command glab repo view $repository --output json 2>/dev/null)
    or return
    set -l project_id (printf '%s' "$project" | command jq -r '.id' 2>/dev/null)
    set -l hostname (printf '%s' "$project" | command jq -r '.web_url | split("/")[2]' 2>/dev/null)
    test -n "$project_id"; and test -n "$hostname"; or return

    set -l endpoint "projects/$project_id/$kind?per_page=20"
    set -l filter '.[] | "\(.id)\t\(.status) · \(.ref)"'
    switch $kind
        case jobs
            set filter '.[] | "\(.id)\t\(.name) (\(.status))"'
        case merge_requests
            set endpoint "$endpoint&state=opened"
            set filter '.[] | "\(.iid)\t\(.title)"'
    end
    command glab api --hostname "$hostname" "$endpoint" 2>/dev/null | command jq -r "$filter" 2>/dev/null
end

# Complete both the standalone command and its glab alias.
complete -c glab -n __fish_use_subcommand -f -a watch-ci -d 'Watch an MR pipeline, pipeline, or job'

for command in glab-watch-ci glab
    set -l condition true
    if test $command = glab
        set condition 'contains -- watch-ci (commandline -opc)[2]'
    end

    complete -c $command -n $condition -f
    complete -c $command -n $condition -a '(__glab_watch_ci_targets merge_requests)'
    complete -c $command -n $condition -s C -l directory -x -a '(__fish_complete_directories)' -d 'Use another local checkout'
    complete -c $command -n $condition -s R -l repo -x -d 'GitLab project path or URL (requires a target)'
    complete -c $command -n $condition -s j -l job -x -a '(__glab_watch_ci_targets jobs)' -d 'Watch a job by ID or URL'
    complete -c $command -n $condition -s p -l pipeline -x -a '(__glab_watch_ci_targets pipelines)' -d 'Watch a pipeline by ID or URL'
    complete -c $command -n $condition -l no-wait -d 'Fetch status once and exit'
    complete -c $command -n $condition -l json -d 'Print the final result as JSON'
    complete -c $command -n $condition -s h -l help -d 'Show help'
end
