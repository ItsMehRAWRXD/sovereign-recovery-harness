#pragma once
#include "agent/compiler_agent.hpp"
#include <string>
#include <vector>
#include <map>
#include <filesystem>

namespace EON_AI {

struct EONCompilationContext {
    std::string target_architecture;
    std::string optimization_level;
    std::string memory_model;
    bool enable_interrupts;
    bool enable_multitasking;
    bool enable_networking;
    bool enable_graphics;
    std::vector<std::string> included_drivers;
    std::string kernel_type;
};

class EONAICompiler {
public:
    explicit EONAICompiler(Agents::CompilerAgent* compiler_agent);
    
    void compile_eon_os_with_intent(const std::string& user_intent);
    void compile_kernel_with_optimization(const std::string& optimization_goal);
    void compile_driver_with_ai(const std::string& driver_name, const std::string& requirements);
    
    EONCompilationContext analyze_os_requirements(const std::string& user_intent);
    std::string generate_optimal_makefile(const EONCompilationContext& context);
    std::vector<std::string> suggest_compiler_flags(const EONCompilationContext& context);
    
    void update_makefile_with_ai_suggestions(const std::string& makefile_path, const EONCompilationContext& context);
    void run_intelligent_build(const std::string& build_intent);
    
    void learn_from_build_results(const std::string& build_log, bool success);
    void optimize_build_performance();
    
private:
    Agents::CompilerAgent* compiler_agent_;
    
    std::string extract_architecture_from_intent(const std::string& intent);
    std::string determine_optimization_strategy(const std::string& intent);
    std::vector<std::string> select_drivers_for_context(const EONCompilationContext& context);
    
    void execute_makefile_generation(const std::string& makefile_content);
    std::string read_current_makefile(const std::string& path);
    void backup_original_makefile(const std::string& path);
};

} // namespace EON_AI
