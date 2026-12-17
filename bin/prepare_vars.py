## This script filters a single vars.py file according to a sample_ids. 
## It takes in input the vars.py file and one or more sample_id(s); 
## then, it writes a copy of the vars.py file with only the variables ocncerning
## the given sample_id.

import argparse
import ast
import re

def is_multiline_string(s):
    """Check if a string is split across multiple lines using triple quotes."""
    return s.strip().startswith(('"""', "'''"))

def find_variables_in_file(file_content):
    """Parse the file content to find variables."""
    variables = {}
    lines = file_content.splitlines()
    code = ""
    for line in lines:
        # Reconstruct multiline strings
        if is_multiline_string(line):
            code += line + '\n'
            if line.strip().endswith(('"""', "'''")) and len(line.strip()) > 3:
                continue
            while not line.strip().endswith(('"""', "'''")):
                line = next(lines)
                code += line + '\n'
        else:
            code += line + '\n'
    
    try:
        parsed_code = ast.parse(code)
        for node in ast.walk(parsed_code):
            if isinstance(node, ast.Assign):
                for target in node.targets:
                    if isinstance(target, ast.Name):
                        variables[target.id] = ast.literal_eval(node.value)
    except Exception as e:
        print(f"Error parsing code: {e}")
    
    return variables

def filter_dict_variable(variable, filter_string):
    """Filter dictionary variable by the input string."""
    if not isinstance(variable, dict):
        raise ValueError("The variable is not a dictionary.")
    return {k: v for k, v in variable.items() if filter_string in k or filter_string in str(v)}

def main():
    parser = argparse.ArgumentParser(description="Filter dictionary variables in a Python file.")
    parser.add_argument("input_file", help="Path to the input Python file.")
    parser.add_argument("filter_string", help="String to filter the dictionary variable.")
    parser.add_argument("output_file", help="Path to the output file.")
    args = parser.parse_args()

    with open(args.input_file, 'r') as file:
        file_content = file.read()

    variables = find_variables_in_file(file_content)

    for var_name, var_value in variables.items():
        if isinstance(var_value, dict):
            filtered_dict = filter_dict_variable(var_value, args.filter_string)
            with open(args.output_file, 'w') as output_file:
                output_file.write(f"{var_name} = {filtered_dict}\n")

if __name__ == "__main__":
    main()
