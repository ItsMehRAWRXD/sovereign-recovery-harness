#pragma once
#include "agent/compiler_agent.hpp"
#include <string>
#include <vector>
#include <map>
#include <memory>
#include <chrono>

namespace IDE_AI {
    class ProjectKnowledgeGraph;
}

namespace EON_AI {

struct HypoCodeSnippet {
    std::string code;
    std::string user_intent;
    std::string language_hint;
};

struct HypoAnalysisReport {
    float performance_impact = 0.0f;
    float resource_contention = 0.0f;
    float architectural_compatibility = 1.0f;
    std::string potential_issues;
    std::string suggested_optimizations;
    std::chrono::steady_clock::time_point timestamp;
};

class HypoMonitor {
public:
    HypoMonitor(Agents::CompilerAgent* compiler_agent, IDE_AI::ProjectKnowledgeGraph* pkg);
    
    HypoAnalysisReport analyze_hypo_code(const HypoCodeSnippet& snippet);
    void learn_from_real_build(const std::string& real_code, const HypoAnalysisReport& hypo_report, const std::string& real_performance_data);
    
private:
    HypoAnalysisReport run_hypo_simulation(const HypoCodeSnippet& snippet);
    void perform_predictive_analysis(HypoAnalysisReport& report, const HypoCodeSnippet& snippet);
    void update_knowledge_graph(const std::string& real_code, const HypoAnalysisReport& hypo_report, const std::string& real_performance_data);
    
    Agents::CompilerAgent* compiler_agent_;
    IDE_AI::ProjectKnowledgeGraph* pkg_;
};

} // namespace EON_AI
