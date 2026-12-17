public enum DefaultLists {
    public static let vocabulary = """
    # Words the speech engine should favour, one per line.
    # Words under 3 characters are ignored: add them as corrections instead.
    GitHub
    Kubernetes
    PostgreSQL
    TypeScript
    macOS
    OAuth
    Docker
    subagent

    """

    public static let corrections = """
    # What the engine writes => what you meant. Several spoken forms can share one line:
    #   post gres, postgres QL => PostgreSQL
    # Matching ignores case. A spoken form also matches next to an apostrophe, hyphen or dot.
    # A later line for the same spoken form replaces an earlier one.
    git hub => GitHub
    post gres, postgres QL => PostgreSQL
    sub-agents, sub agents => subagents
    sub-agent, sub agent => subagent

    """
}
