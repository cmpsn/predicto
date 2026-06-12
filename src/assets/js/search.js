(function () {
    const MIN_QUERY_LENGTH = 3;
    const SEARCH_DEBOUNCE_MS = 350;
    const CONTENT_SWAP_CLASS = "content-swap-enter";
    const FEEDBACK_FADE_CLASS = "search-feedback-fade";

    const normalizeText = (value) => {
        return String(value || "")
            .normalize("NFD")
            .replace(/[\u0300-\u036f]/g, "")
            .replace(/[\r\n\s]+/g, " ")
            .trim()
            .toLowerCase();
    };

    const escapeHtml = (value) => {
        return String(value || "")
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/"/g, "&quot;")
            .replace(/'/g, "&#39;");
    };

    const renderPostCard = (post, resolvedUrl) => {
        const dateMarkup = post.date ? `<p>${escapeHtml(post.date)}</p>` : "";
        const descriptionMarkup = post.description ? `<p>${escapeHtml(post.description)}</p>` : "";

        return [
            '<article class="post-list-item">',
            `<h3><a href="${escapeHtml(resolvedUrl)}">${escapeHtml(post.title)}</a></h3>`,
            dateMarkup,
            descriptionMarkup,
            "</article>",
        ].join("");
    };

    document.addEventListener("DOMContentLoaded", () => {
        const input = document.querySelector("[data-search-input]");
        const clearButton = document.querySelector("[data-search-clear]");
        const feedback = document.querySelector("[data-search-feedback]");
        const results = document.querySelector("[data-search-results]");
        const defaultPosts = document.querySelector("[data-default-posts]");
        const homeLink = document.querySelector("header > a[href]");

        if (!input || !clearButton || !feedback || !results || !defaultPosts || !homeLink) {
            return;
        }

        const pagination = document.querySelector('main > nav[aria-label="Pagination"]');
        const tagsSection = document.querySelector("#tags");
        const searchIndexPath = results.dataset.searchIndexPath;
        const siteRootUrl = new URL(homeLink.getAttribute("href"), window.location.href);

        let debounceTimerId = null;
        let cachedPosts = null;
        let loadingPromise = null;

        const clearPendingSearch = () => {
            if (debounceTimerId !== null) {
                clearTimeout(debounceTimerId);
                debounceTimerId = null;
            }
        };

        const setFeedback = (message, state) => {
            feedback.textContent = message;
            if (state) {
                feedback.dataset.state = state;
            } else {
                delete feedback.dataset.state;
            }

            feedback.classList.remove(FEEDBACK_FADE_CLASS);
            void feedback.offsetWidth;
            feedback.classList.add(FEEDBACK_FADE_CLASS);
        };

        const animateContainer = (element) => {
            if (!element) {
                return;
            }

            element.classList.remove(CONTENT_SWAP_CLASS);
            void element.offsetWidth;
            element.classList.add(CONTENT_SWAP_CLASS);
        };

        const setSearchMode = (enabled) => {
            defaultPosts.hidden = enabled;
            results.hidden = !enabled;

            if (pagination) {
                pagination.hidden = enabled;
            }

            if (tagsSection) {
                tagsSection.hidden = enabled;
            }
        };

        const resetSearchState = () => {
            clearPendingSearch();
            input.value = "";
            results.innerHTML = "";
            setFeedback("", "");
            setSearchMode(false);
            animateContainer(defaultPosts);
        };

        const loadPosts = async () => {
            if (cachedPosts) {
                return cachedPosts;
            }

            if (!loadingPromise) {
                loadingPromise = fetch(searchIndexPath, { cache: "force-cache" })
                    .then((response) => {
                        if (!response.ok) {
                            throw new Error(`Solicitarea de căutare a eșuat cu statusul ${response.status}`);
                        }

                        return response.json();
                    })
                    .then((posts) => {
                        cachedPosts = posts.map((post) => {
                            const tags = Array.isArray(post.tags) ? post.tags : [];

                            return {
                                ...post,
                                normalizedSearchText: normalizeText([
                                    post.title,
                                    post.description,
                                    tags.join(" "),
                                ].join(" ")),
                            };
                        });

                        return cachedPosts;
                    })
                    .catch((error) => {
                        loadingPromise = null;
                        throw error;
                    });
            }

            return loadingPromise;
        };

        const runSearch = async () => {
            const normalizedQuery = normalizeText(input.value);

            if (!normalizedQuery) {
                results.innerHTML = "";
                setFeedback("", "");
                setSearchMode(false);
                animateContainer(defaultPosts);
                return;
            }

            if (normalizedQuery.length < MIN_QUERY_LENGTH) {
                results.innerHTML = "";
                setFeedback(`Introduceți cel puțin ${MIN_QUERY_LENGTH} caractere pentru căutare.`, "error");
                setSearchMode(false);
                return;
            }

            setFeedback("Se caută...", "pending");

            try {
                const posts = await loadPosts();
                const matches = posts.filter((post) => {
                    return post.normalizedSearchText.includes(normalizedQuery);
                });

                setSearchMode(true);

                if (matches.length === 0) {
                    results.innerHTML = "<p>Nu s-a găsit niciun articol pentru această căutare.</p>";
                    setFeedback("0 rezultate", "success");
                    animateContainer(results);
                    return;
                }

                results.innerHTML = [
                    `<p class="search-results-summary">Rezultat${matches.length === 1 ? "" : "e"} pentru "${escapeHtml(input.value.trim())}":</p>`,
                    matches.map((post) => {
                        const resolvedUrl = new URL(post.url, siteRootUrl).href;
                        return renderPostCard(post, resolvedUrl);
                    }).join(""),
                ].join("");
                setFeedback(`${matches.length} rezultat${matches.length === 1 ? "" : "e"} găsite.`, "success");
                animateContainer(results);
            } catch (error) {
                results.innerHTML = "";
                setFeedback("Căutarea este temporar indisponibilă", "error");
                setSearchMode(false);
                console.error(error);
            }
        };

        input.addEventListener("input", (event) => {
            const normalizedQuery = normalizeText(event.target.value);

            clearPendingSearch();

            if (!normalizedQuery) {
                results.innerHTML = "";
                setFeedback("", "");
                setSearchMode(false);
                animateContainer(defaultPosts);
                return;
            }

            if (normalizedQuery.length < MIN_QUERY_LENGTH) {
                results.innerHTML = "";
                setFeedback(`Introduceți cel puțin ${MIN_QUERY_LENGTH} caractere pentru căutare.`, "error");
                setSearchMode(false);
                return;
            }

            debounceTimerId = setTimeout(() => {
                debounceTimerId = null;
                void runSearch();
            }, SEARCH_DEBOUNCE_MS);
        });

        clearButton.addEventListener("click", () => {
            resetSearchState();
            input.focus();
        });
    });
})();
